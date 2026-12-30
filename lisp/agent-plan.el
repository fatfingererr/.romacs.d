;;; agent-plan.el --- Project one step from a shared plan -*- lexical-binding: t; -*-

(require 'cl-lib)
(defvar fatfingererr/plan--active (make-hash-table :test 'eq))
(defvar fatfingererr/plan--serial 0)
(defvar fatfingererr/plan-worker-expanded-functions nil
  "Observers called with a handle and macro name after worker expansion.")
(cl-defstruct (fatfingererr/plan (:constructor fatfingererr/plan--make))
  handle source version pending results workers)

(defun fatfingererr/plan--lookup (handle &optional stale-ok)
  (let ((p (gethash (car-safe handle) fatfingererr/plan--active)))
    (unless (and p (equal handle (fatfingererr/plan-handle p)))
      (user-error "Unknown or expired plan"))
    (unless (or stale-ok (equal (fatfingererr/plan-version p)
                                (funcall (fatfingererr/plan-source p))))
      (user-error "Source changed. Start a fresh plan"))
    p))

(defun fatfingererr/plan-start (name source steps)
  "Register ordered STEPS as (ID TEXT SELECTORS CHECK [STOP]).
SOURCE returns an immutable version identifier. Each selector is (ID INDEX...)
for zero-based fields of a previous result. CHECK validates a small result list.
STOP ends a worker's brief after that step. The next worker can resume by handle."
  (unless (and name (symbolp name) (not (gethash name fatfingererr/plan--active))
               (functionp source) (consp steps) (proper-list-p steps))
    (user-error "Invalid or active plan name, source or steps"))
  (let ((seen nil) (version (funcall source))
        (handle (list name (emacs-pid) (cl-incf fatfingererr/plan--serial))))
    (unless version (user-error "Missing source version"))
    (dolist (step steps)
      (pcase-let ((`(,id ,text ,needs ,check . ,tail) step))
        (unless (and (or (integerp id) (and id (symbolp id)))
                     (not (memq id seen)) (stringp text)
                     (proper-list-p needs) (functionp check) (<= (length tail) 1)
                     (cl-every (lambda (s) (and (consp s) (memq (car s) seen)
                                                (consp (cdr s))
                                                (cl-every #'natnump (cdr s)))) needs))
          (user-error "Bad step or forward reference at %s" id))
        (push id seen)))
    (puthash name (fatfingererr/plan--make
                   :handle handle :source source :version version
                   :pending (copy-tree steps) :results nil)
             fatfingererr/plan--active)
    (copy-sequence handle)))

(defun fatfingererr/plan--field (value)
  (if (stringp value) (substring-no-properties value) value))

(defun fatfingererr/plan--brief (step results)
  (when step
    (append (list (car step) (fatfingererr/plan--field (cadr step)))
            (mapcar (lambda (spec)
                      (let ((xs (cdr (assq (car spec) results))))
                        (cons (car spec)
                              (mapcar (lambda (n)
                                        (unless (< n (length xs))
                                          (user-error "Missing field %s of %s" n (car spec)))
                                        (fatfingererr/plan--field (nth n xs)))
                                      (cdr spec)))))
                    (nth 2 step)))))

(defun fatfingererr/plan-next (handle)
  "Return just the current question and its requested inputs, or nil."
  (let ((p (fatfingererr/plan--lookup handle)))
    (fatfingererr/plan--brief (car (fatfingererr/plan-pending p))
                              (fatfingererr/plan-results p))))

(defun fatfingererr/plan-commit (handle id answer)
  "Store ANSWER once. Return (ANSWER NEXT), omitting NEXT at a worker boundary.
Use only small scalar fields. Large objects should stay in the runtime."
  (let* ((p (fatfingererr/plan--lookup handle))
         (pending (fatfingererr/plan-pending p))
         (step (car pending)))
    (unless (and step (eq id (car step))) (user-error "Step out of order"))
    (unless (and (proper-list-p answer) (<= (length answer) 64)
                 (cl-every (lambda (v) (or (numberp v) (symbolp v)
                                           (and (stringp v) (<= (length v) 256)))) answer)
                 (funcall (nth 3 step) answer))
      (user-error "Invalid answer for %s" id))
    (dolist (later (cdr pending))
      (dolist (selector (nth 2 later))
        (when (and (eq (car selector) id)
                   (cl-some (lambda (i) (>= i (length answer))) (cdr selector)))
          (user-error "Missing required field of %s" id))))
    (let* ((saved (mapcar #'fatfingererr/plan--field answer))
           (results (cons (cons id saved) (fatfingererr/plan-results p)))
           (next (fatfingererr/plan--brief (cadr pending) results)))
      (unless (and (eq p (fatfingererr/plan--lookup handle))
                   (eq pending (fatfingererr/plan-pending p)))
        (user-error "Another worker advanced this plan"))
      (setf (fatfingererr/plan-results p) results
            (fatfingererr/plan-pending p) (cdr pending))
      (list answer (unless (nth 4 step) next)))))

(defun fatfingererr/plan-finish (handle &optional discard)
  "Release HANDLE after completion. DISCARD also permits stale or incomplete plans."
  (let ((p (fatfingererr/plan--lookup handle discard)))
    (when (and (fatfingererr/plan-pending p) (not discard))
      (user-error "Plan incomplete"))
    (dolist (worker (fatfingererr/plan-workers p))
      (when (eq (symbol-function (car worker)) (cdr worker))
        (fmakunbound (car worker))))
    (remhash (car handle) fatfingererr/plan--active)
    (length (fatfingererr/plan-results p))))

(defun fatfingererr/plan--aggregate (kind values)
  (pcase kind
    ((or 'sum 'count) (list values))
    ('distinct (list (hash-table-count values)))
    ((or 'top 'groups)
     (let (keys best)
       (maphash (lambda (k _v) (push k keys)) values)
       (setq keys (sort keys (lambda (a b) (if (numberp a) (< a b) (string< a b)))))
       (if (eq kind 'groups)
           (mapcar (lambda (k) (gethash k values)) keys)
         (unless keys (user-error "No groups to rank"))
         (setq best (car keys))
         (dolist (k (cdr keys))
           (when (> (gethash k values) (gethash best values)) (setq best k)))
         (list best (gethash best values)))))))

(defmacro fatfingererr/plan-fold (each &rest reducers)
  "Traverse EACH once with pure REDUCERS. EACH is a row macro taking a body.
Return flat fields from (sum X), (count TEST), (distinct X), (top K X)
or (groups K X). Group keys are all numbers or all strings. Rank by sum,
breaking ties by smallest key. Groups emit sums in ascending key order."
  ;; Short names in a row body must never capture an accumulator.
  (let (bindings body fields)
    (dolist (r reducers)
      (let* ((kind (car r)) (x (cadr r)) (v (make-symbol "value")))
        (unless (and (memq kind '(count sum distinct top groups))
                     (= (length r) (if (memq kind '(groups top)) 3 2)))
          (error "Invalid reducer %S" r))
        (push `(,v ,(if (memq kind '(sum count)) 0 '(make-hash-table :test 'equal))) bindings)
        (push (pcase kind
                ('sum `(cl-incf ,v ,x))
                ('count `(when ,x (cl-incf ,v)))
                ('distinct `(puthash ,x t ,v))
                (_ `(cl-incf (gethash ,x ,v 0) ,(nth 2 r)))) body)
        (push `(fatfingererr/plan--aggregate ',kind ,v) fields)))
    `(let ,(nreverse bindings)
       (,each (progn ,@(nreverse body)))
       (append ,@(nreverse fields)))))

(defun fatfingererr/plan--worker (name handle each)
  "Bind a short macro to one plan and one row macro, returning its name."
  (let* ((p (fatfingererr/plan--lookup handle))
         (h (copy-sequence (fatfingererr/plan-handle p)))
         (rows (and each (indirect-function each))))
    (unless name
      ;; Skip even unbound names that another task has already interned.
      (let ((i (nth 2 h)))
        (while (intern-soft (format "p%d" i)) (cl-incf i))
        (setq name (intern (format "p%d" i)))))
    (when (or (boundp name) (fboundp name) (special-variable-p name))
      (user-error "Already bound: %s" name))
    (let ((worker
           (cons 'macro
                 (lambda (id &rest forms)
                   ;; Check ownership here. Commit checks the live source.
                   (fatfingererr/plan--lookup h t)
                   (prog1
                       (list 'fatfingererr/plan-commit (list 'quote (copy-sequence h)) id
                             (if (eq (car forms) :values)
                                 (cons 'list (cdr forms))
                               (unless (and rows (macrop each)
                                            (eq rows (indirect-function each)))
                                 (user-error "Missing or changed row macro: %s" each))
                               (cons 'fatfingererr/plan-fold (cons each forms))))
                     (run-hook-with-args 'fatfingererr/plan-worker-expanded-functions
                                         (copy-sequence h) name))))))
      (fset name worker)
      (push (cons name worker) (fatfingererr/plan-workers p))
      name)))

(defmacro fatfingererr/plan-define (name handle each)
  "Return a short worker macro for HANDLE. Use nil for a fresh short NAME.
Keep HANDLE local. The macro captures its value once, even across agents.
EACH binds fields for plan-fold. Use (NAME ID :values EXPR...) for scalars.
Use the returned name only in this editor and plan. Recreate after finish."
  (declare (indent 2))
  `(fatfingererr/plan--worker ',name ,handle ',each))

(provide 'agent-plan)
;;; agent-plan.el ends here
