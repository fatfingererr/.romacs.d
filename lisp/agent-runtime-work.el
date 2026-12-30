;;; agent-runtime-work.el --- Attribute skill work to Romacs callers -*- lexical-binding: t; -*-

(require 'agent-logic)
;; agent-elisp.el is loaded by path before this module.
(require 'ring)

(defvar fatfingererr/config-directory)
(defvar ffw--events (make-ring 1024) "Recent metadata, newest first, local to this editor.")
(defvar ffw--serial 0)
(defvar ffw--actor nil "Verified session metadata for this synchronous tool call.")
(defvar ffw--missed 0)
(defvar ffw--eval-id nil)
(defvar ffw--coverage nil "Aggregate exclusions and retention counters only.")
(declare-function ffw--bindings "agent-runtime-work" (rows))

(defun ffw--eligible (op args)
  "Reject operations on configuration sources even across later calls."
  (let* ((arg (car args))
         (h (pcase op
              ((or 'join 'advance 'close 'start 'commit 'finish 'publish 'fetch) arg)
              ('worker (cadr args))
              ((or 'picture 'record) (car-safe arg))))
         (name (if (consp h) (car h) h))
         (w (gethash name ffl--worlds)))
    (not (or (memq name '(logic-demo logic-peer))
             (and w (ffw--config-p (ffl--world-source w)))))))

(defun ffw--config-p (path)
  (and (stringp path)
       (let ((case-fold-search t))
         (string-match-p "\\(?:\\`\\|[/\\\\]\\)\\.romacs\\.d\\(?:[/\\\\]\\|\\'\\)" path))))

(defun ffw--outside (dir)
  "Only accept a known local working directory outside the configuration."
  (when (and (stringp dir) (file-name-absolute-p dir)
             (not (file-remote-p dir)) (not (ffw--config-p dir)))
    (let ((root (file-name-as-directory (file-truename fatfingererr/config-directory)))
          (path (file-name-as-directory (file-truename dir))))
      (unless (or (ffw--config-p path) (string-prefix-p root path t))
        path))))

(defun ffw--session (s)
  (when-let* ((dir (ffw--outside (romacs-agent-cwd s)))
              (id (romacs-agent-id s)))
    (let ((opts (romacs-agent-options s)))
      (list :project dir :agent (romacs-agent-harness s) :role (plist-get opts :role)
            :parent (plist-get opts :parent) :session id
            :model (or (romacs-agent-model s) "Unknown model")
            :turn (1+ (or (romacs-agent-turns s) 0)) :input (romacs-agent-input-seq s)))))

(defun ffw--caller ()
  (when-let* ((available (fboundp 'romacs-agent-tools--caller))
              (id (romacs-agent-tools--caller))
              (s (cl-find id (romacs-agent-sessions) :key #'romacs-agent-id :test #'equal)))
    (ffw--session s)))

(defun ffw--emit (chapter key name type action)
  "Store identifiers and an operation. Do not retain arguments or return values."
  (when (and ffw--actor (not (ffw--config-p load-file-name))
             (not (ffw--config-p (format "%s" name))))
    (when (= (ring-length ffw--events) (ring-size ffw--events)) (ffw--count 'skill-evicted))
    (let ((event (list :serial (cl-incf ffw--serial) :actor ffw--actor :chapter chapter
                       :eval ffw--eval-id :key (ffl--copy key) :name (format "%s" name)
                       :type type :action action)))
      (ring-insert ffw--events event)
      event)))

(defconst ffw--kinds '(world fact picture proposition truth general limit))
(defconst ffw--domain-kinds
  '((defworld defstate)
    (defobject defrelation deffact defobserver)
    (defpicture defprojection)
    (defproposition defhypothesis defconstraint)
    (defrule defvalidator definvariant)
    (defaction defgoal defworkflow)
    (deflimit defcapability))
  "Declared domain roles by chapter. A role never certifies a fact.")

(defvar ffw--domain (make-hash-table :test 'eq :weakness 'key)
  "Live function object to its original definition event. Never retain dead code.")
(defvar ffw--uses nil "One use record per definition in a synchronous evaluation.")

(defun ffw--active (name)
  (when-let* ((fn (symbol-function name))
              (event (gethash fn ffw--domain)))
    (and (eq name (cadr (plist-get event :key))) event)))

(defun fatfingererr/skill-index (&optional name)
  "List current domain operations for the caller's project, optionally just NAME.
Only return declared metadata. Each generation belongs to this editor."
  (let ((project (plist-get ffw--actor :project)) rows)
    (when project
      (maphash
       (lambda (_ e)
         (let ((s (cadr (plist-get e :key))))
           (when (and (or (null name) (eq name s)) (eq e (ffw--active s))
                      (equal project (plist-get (plist-get e :actor) :project)))
             (push (list s (plist-get e :serial) (plist-get e :type)
                         (plist-get e :kind) (plist-get e :args) (plist-get e :purpose))
                   rows))))
       ffw--domain))
    (ffl--copy (sort rows (lambda (a b) (string< (car a) (car b)))))))

(defun fatfingererr/skill-ref (name generation)
  "Return NAME only for the exact live project operation at GENERATION."
  (let ((e (ffw--active name)))
    (unless (and e ffw--actor (eql generation (plist-get e :serial))
                 (equal (plist-get ffw--actor :project)
                        (plist-get (plist-get e :actor) :project)))
      (user-error "Unknown or stale project operation: %s" name))
    name))

(defun ffw--declare (key chapter type kind args purpose)
  "Attach an explicit declaration to the newly installed binding."
  (when-let* ((s (cadr key)) (e (ffw--emit chapter key s type "Defined")))
    (nconc e (list :kind kind :generation (plist-get e :serial)
                   :args (and (cl-every #'symbolp args) (copy-sequence args))
                   :purpose (and purpose (substring-no-properties purpose))))
    (puthash (symbol-function s) e ffw--domain)))

(defun ffw--check-owner (key)
  (when ffw--actor
    (let ((e (ffw--active (cadr key))))
      (unless (and (equal key (plist-get e :key))
                   (equal (plist-get ffw--actor :project)
                          (plist-get (plist-get e :actor) :project)))
        (user-error "Stale or foreign skill definition: %s" (cadr key))))))

(defun ffw--used (key action)
  "Aggregate repeated successful calls within one evaluation."
  (when ffw--actor
    (condition-case nil
        (let* ((s (cadr key)) (e (ffw--active s)) (row (and ffw--uses (gethash key ffw--uses))))
          (when (and (equal key (plist-get e :key)) (not (ffw--config-p load-file-name)))
            (if row (cl-incf (plist-get row :count))
              (when-let* ((use (ffw--emit (plist-get e :chapter) key s (plist-get e :type) action)))
                (nconc use (list :count 1 :generation (plist-get e :serial)
                                 :kind (plist-get e :kind) :purpose (plist-get e :purpose)))
                (when ffw--uses (puthash key use ffw--uses))))))
      (error (cl-incf ffw--missed)))))

(defun ffw--definer (type name kind args body)
  (let* ((legacy (cl-position kind ffw--kinds))
         (index (or legacy (cl-position-if (lambda (ks) (memq kind ks)) ffw--domain-kinds)))
         (doc (and (cdr body) (stringp (car body)) (pop body)))
         (key (list 'skill name (make-symbol "generation")))
         (action (if (eq type 'defmacro) "Expanded" "Called"))
         declarations)
    (unless (and index name (symbolp name) (not (keywordp name)) (proper-list-p args)
                 (or legacy (and doc (not (string-blank-p doc)) (<= (length doc) 120)
                                 (not (string-match-p "[[:cntrl:]]" doc))
                                 (not (ffw--config-p doc)))))
      (user-error "Use a domain type, argument list and short purpose for %s" name))
    (while (eq (car-safe (car body)) 'declare) (push (pop body) declarations))
    `(progn
       (when (or (fboundp ',name) (boundp ',name)) (user-error "Name already bound: %s" ',name))
       (,type ,name ,args
         ,@(when doc (list doc))
         ,@(nreverse declarations)
         ,@(unless legacy `((ffw--check-owner ',key)))
         (prog1 (progn ,@body) (ffw--used ',key ,action)))
       (ffw--declare ',key ,(1+ index) ',type ',kind ',args ,(unless legacy doc))
       ',name)))

(defmacro fatfingererr/define-skill-function (name kind args &rest body)
  "Define a project operation. Start BODY with its short public purpose.
KIND declares the semantic role, for example defrule or defprojection."
  (declare (indent 3))
  (ffw--definer 'defun name kind args body))

(defmacro fatfingererr/define-skill-macro (name kind args &rest body)
  "Define domain syntax. A successful expansion records no verified fact.
Use a defxxx KIND and a short purpose. Original chapter names remain valid."
  (declare (indent 3))
  (ffw--definer 'defmacro name kind args body))

(defvar ffw--activities (make-ring 2048) "Completed calls, separate from skill metadata.")
(defvar ffw--eval-serial 0)
(defvar ffw--task nil)
(defvar ffw--observations nil)

(defun ffw--count (reason)
  (cl-incf (alist-get reason ffw--coverage 0)))

(defun ffw--excluded-code (code)
  (let ((case-fold-search t))
    (or (not (stringp code))
        (string-match-p "\\.romacs\\.d\\|fatfingererr/config-directory\\|fatfingererr/logic-demo" code))))

(defconst ffw--forms
  '(("let" . 3) ("let*" . 3) ("cl-flet" . 3) ("cl-labels" . 3)
    ("with-temp-buffer" . 3) ("with-current-buffer" . 3)
    ("directory-files" . 2) ("directory-files-recursively" . 2)
    ("insert-file-contents" . 2) ("process-file" . 2) ("file-truename" . 2)
    ("defmacro" . 6) ("cl-defmacro" . 6) ("fatfingererr/plan-define" . 6)
    ("defun" . 6) ("cl-defun" . 6) ("defvar" . 1) ("defvar-local" . 1) ("defconst" . 1)
    ("fatfingererr/define-skill-macro" . 6) ("fatfingererr/define-logical-skill" . 4)))

(defun ffw--scan (code &optional definitions)
  "Count supported syntax, never interpret source as evidence of execution."
  (if (> (length code) 65536) '(:partial t)
    (with-temp-buffer
      (set-syntax-table emacs-lisp-mode-syntax-table)
      (insert code)
      (let* ((ast (fatfingererr/agent-ast (current-buffer)))
             (partial (or (plist-get ast :stopped)
                          (cl-some (lambda (d) (memq (cadr d) '(unclosed mismatched depth-limit
                                                          unexpected-close unclosed-string)))
                                   (plist-get ast :diagnostics))))
             counts rows)
        (cl-labels
            ((visit (node)
               (let* ((kids (qr-el--kids node)) (head (qr-el--head node))
                      (role (qr-el-node-role node)))
                 (unless (memq role '(data quote template literal opaque incomplete))
                   (when (eq role 'indirect-call)
                     (when-let* ((kind (car (assoc (qr-el--name node) ffw--forms))))
                       (cl-incf (alist-get kind counts 0 nil #'equal))))
                   (when (and head (eq role 'form))
                     (when-let* ((kind (car (assoc head ffw--forms))))
                       (cl-incf (alist-get kind counts 0 nil #'equal)))
                     (when (and definitions (not partial)
                                (member head '("defmacro" "cl-defmacro" "defun" "cl-defun"
                                               "defvar" "defconst" "defvar-local")))
                       (when-let* ((id (qr-el--name (cadr kids))))
                         (let* ((sym (intern-soft id))
                                (var (member head '("defvar" "defconst" "defvar-local"))))
                           (unless (and var sym (boundp sym))
                             (push (list id head var (and sym (symbol-function sym))) rows))))))
                   (mapc #'visit kids)))))
          (mapc #'visit (plist-get ast :roots)))
        (list :syntax counts :partial (and partial t) :bindings (delete-dups rows))))))

(defun ffw--scan-safe (code &optional definitions)
  (condition-case nil (save-match-data (ffw--scan code definitions))
    (error '(:partial t))))

(defun ffw--observe (type outcome)
  "Record a trusted operation outcome inside this evaluation only."
  (when (and ffw--actor ffw--eval-id)
    (push (cons type outcome) ffw--observations)))

(defun ffw--around-eval (fn code)
  "Account for each eligible evaluator entry, preserving returns and signals."
  (let* ((parent ffw--eval-id)
         (ffw--actor (unless (ffw--excluded-code code) (ignore-errors (ffw--caller))))
         (ffw--eval-id (and ffw--actor (cl-incf ffw--eval-serial)))
         (fatfingererr/runtime-session (or (plist-get ffw--actor :session)
                                           fatfingererr/runtime-session))
         (ffw--uses (and ffw--actor (make-hash-table :test 'equal)))
         (ffw--task nil) (ffw--observations nil))
    (if (not ffw--actor)
        (progn (ffw--count (if (ffw--excluded-code code) 'configuration 'unattributed))
               (funcall fn code))
      (let* ((scan (ffw--scan-safe code t)) (start (float-time)) (outcome 'interrupted))
        (unwind-protect
            (condition-case err
                (prog1 (funcall fn code) (setq outcome 'returned))
              (quit (setq outcome 'quit) (signal (car err) (cdr err)))
              (error (setq outcome 'error) (signal (car err) (cdr err))))
          (condition-case nil
              (save-match-data
                (when (= (ring-length ffw--activities) (ring-size ffw--activities))
                  (ffw--count 'evicted))
                (ring-insert
                 ffw--activities
                 (list :serial (list 'eval ffw--eval-id) :actor ffw--actor
                       :eval ffw--eval-id :parent parent :task ffw--task
                       :type 'evaluation :name "Romacs Lisp" :action (symbol-name outcome)
                       :syntax (plist-get scan :syntax) :partial (plist-get scan :partial)
                       :observed (nreverse ffw--observations)
                       :ms (* 1000 (- (float-time) start))))
                (when (eq outcome 'returned) (ffw--bindings (plist-get scan :bindings))))
            (error (cl-incf ffw--missed))))))))

(defun ffw--bindings (rows)
  (pcase-dolist (`(,id ,type ,var ,old) rows)
    (when-let* ((sym (intern-soft id)))
      (when (if var (boundp sym)
              (and (fboundp sym) (not (eq old (symbol-function sym)))
                   (eq (and (macrop sym) t) (and (string-suffix-p "macro" type) t))))
        (ffw--emit 'others (list 'binding sym (1+ ffw--serial)) id type "Defined")))))

(defun ffw--contract (spec)
  "Project the typed declarations of an AI-defined contract."
  (let* ((name (plist-get spec :name)) (v (plist-get spec :version))
         (key (list 'contract name v)))
    (ffw--emit 4 key (format "%s v%d" name v) 'define-logical-skill "Registered")
    (pcase-dolist (`(,field ,chapter ,type)
                   '((:objects 2 defobject) (:relations 2 defrelation)
                     (:agents 7 defagent) (:claims 4 defproposition) (:goals 6 defgoal)))
      (dolist (row (plist-get spec field))
        (let* ((id (if (consp row) (car row) row))
               (detail (if (consp row) (format "  %S" (cdr row)) "")))
          (ffw--emit chapter (list key field id) (format "%s v%d / %s%s" name v id detail)
                     type "Declared"))))))

(defun ffw--logical-event (op args result)
  (let* ((arg (car args))
         (h (pcase op ('open result) ((or 'join 'advance 'close) arg) (_ (car arg))))
         (w (gethash (car-safe h) ffl--worlds))
         (label (format "%s / generation %s" (car h) (nth 3 h))))
    (unless (or (and w (ffw--config-p (ffl--world-source w)))
                (memq (car h) '(logic-demo logic-peer)))
     (when ffw--eval-id (setq ffw--task (ffl--copy (if (eq op 'advance) result h))))
     (pcase op
      ('open
       (ffw--emit 1 h label 'defworld
                  (format "Opened / revision ID %.12s" (secure-hash 'sha256 (ffl--world-rev w)))))
      ('advance
       (ffw--emit 1 h label 'defworld "Archived")
       (ffw--emit 1 result (format "%s / generation %s" (car result) (nth 3 result))
                  'defworld (format "Advanced / revision ID %.12s"
                                    (secure-hash 'sha256 (ffl--world-rev w)))))
      ('close (ffw--emit 1 h label 'defworld "Closed"))
      ('join (ffw--emit 3 h label 'defagent (format "Joined as %s" (cadr args))))
      ('picture (ffw--emit 3 h label 'defpicture "Projected"))
      ('record
       (unless (eq result 'duplicate)
         (dolist (id result)
           (let* ((v (ffl--value w id)) (state (plist-get v :state))
                  (fact (eq id (nth 2 args))))
             (ffw--emit (cond (fact 2) ((eq state 'inferred) 5) (t 7))
                        h (format "%s / %s" label id)
                        (if fact (pcase (nth 3 args) ('hypothesis 'defhypothesis)
                                        ('observation 'observation) (_ 'deffact))
                          'defproposition)
                        (format "%s [%s] / %d evidence IDs%s"
                                (or (plist-get v :truth) "unresolved") state
                                (length (plist-get v :evidence))
                                (if fact "" (format " / inputs %S"
                                                    (cdr (assq id (plist-get (ffl--world-spec w)
                                                                             :deps)))))))))))))))

(defun ffw--after (op args result)
  "Called after success only. Keep the original API return value intact."
  (let ((a (car args)))
    (when (and ffw--eval-id (memq op '(start worker commit finish)))
      (setq ffw--task (ffl--copy (pcase op ('start result) ('worker (cadr args)) (_ a)))))
    (pcase op
      ('register (ffw--contract (gethash a ffl--skills)))
      ('start (ffw--emit 6 result a 'defplan "Started"))
      ('worker (ffw--emit 6 (cadr args) result 'defmacro
                          (format "Defined for %s / rows %s" (caadr args) (or (nth 2 args) "none"))))
      ('commit (ffw--emit 6 a (car a) 'defplan (format "Committed step %s" (cadr args))))
      ('finish (ffw--emit 6 a (car a) 'defplan "Released"))
      ('publish (ffw--emit 3 result a 'defhandoff "Published"))
      ('fetch (ffw--emit 3 a (car a) 'defhandoff "Fetched"))
      ('report (ffw--emit 6 (list 'report a) a 'runtime-register "Registered"))
      ('run (ffw--emit 6 (list 'report a) a 'runtime-run "Ran"))
      (_ (ffw--logical-event op args result)))))

(defmacro ffw--watch (fn op)
  (let ((observer (intern (format "ffw--watch-%s" op))))
    `(progn
       (defun ,observer (original &rest args)
         (let* ((track (and ffw--actor (ignore-errors (ffw--eligible ',op args))))
                (result (apply original args)))
           (when track
             (condition-case nil (save-match-data (ffw--after ',op args result))
               (error (cl-incf ffw--missed))))
           result))
       (unless (advice-member-p #',observer ',fn)
         (advice-add ',fn :around #',observer)))))

(ffw--watch fatfingererr/logic-open open)
(ffw--watch fatfingererr/logic-close close)
(ffw--watch fatfingererr/logic-advance advance)
(ffw--watch fatfingererr/logic-register register)
(ffw--watch fatfingererr/logic-join join)
(ffw--watch fatfingererr/logic-record record)
(ffw--watch fatfingererr/logic-picture picture)
(ffw--watch fatfingererr/plan-start start)
(ffw--watch fatfingererr/plan--worker worker)
(ffw--watch fatfingererr/plan-commit commit)
(ffw--watch fatfingererr/plan-finish finish)
(ffw--watch fatfingererr/runtime-publish publish)
(ffw--watch fatfingererr/runtime-fetch fetch)
(ffw--watch fatfingererr/runtime-register report)
(ffw--watch fatfingererr/runtime--execute run)

(defun ffw--worker-expanded (handle name)
  (when ffw--actor
    (condition-case nil
        (when (ffw--eligible 'commit (list handle))
          (ffw--emit 6 handle name 'defmacro (format "Expanded for %s" (car handle))))
      (error (cl-incf ffw--missed)))))

(add-hook 'fatfingererr/plan-worker-expanded-functions #'ffw--worker-expanded)

(defun ffw--without-capture (fn &rest args)
  (let ((ffw--actor nil)) (apply fn args)))

(dolist (fn '(fatfingererr/logic-demo fatfingererr/logic-skill))
  (unless (advice-member-p #'ffw--without-capture fn)
    (advice-add fn :around #'ffw--without-capture)))

(unless (advice-member-p #'ffw--around-eval 'romacs-mcp-eval-string)
  (advice-add 'romacs-mcp-eval-string :around #'ffw--around-eval))

(provide 'agent-runtime-work)
;;; agent-runtime-work.el ends here
