;;; agent-logic.el --- Evidence-backed propositional skills -*- lexical-binding: t; -*-

(require 'cl-lib)
(require 'subr-x)
(require 'agent-runtime)
(require 'agent-plan)

(defvar my/config-directory)
(declare-function my/ai-usage-summary "ai-usage" (run-id))
(define-error 'my/logic-error "Invalid logical operation" 'user-error)

(defun ffl--fail (msg &rest args)
  (signal 'my/logic-error (list (apply #'format msg args))))

(defun ffl--copy (v)
  "Copy the acyclic data trees returned by this API, including strings."
  (cond ((stringp v) (substring-no-properties v))
        ((consp v) (mapcar #'ffl--copy v))
        (t v)))

(defun ffl--id (x)
  (unless (and (symbolp x) x (not (eq x t)) (not (keywordp x)))
    (ffl--fail "Expected a symbolic ID, got %s" (type-of x)))
  x)

(defun ffl--text (x)
  (unless (and (stringp x) (<= 1 (length x) 256)
               (not (string-match-p "[[:cntrl:]]" x)) (not (string-blank-p x)))
    (ffl--fail "Expected a short, single-line identifier"))
  (substring-no-properties x))

;; 5 and 6. The interpreter only accepts this finite, ground fragment.
(defun ffl--deps (expr &optional depth)
  "Validate EXPR before use, including branches that might short-circuit."
  (when (> (or depth 0) 32) (ffl--fail "Formula too deep"))
  (if (symbolp expr) (list (ffl--id expr))
    (unless (and (consp expr) (proper-list-p expr)
                 (pcase (car expr)
                   ('not (= 2 (length expr)))
                   ((or 'implies 'iff) (= 3 (length expr)))
                   ((or 'and 'or 'N) (<= 2 (length expr) 65))))
      (ffl--fail "Unsupported operator or arity"))
    (delete-dups (cl-loop for x in (cdr expr)
                          append (ffl--deps x (1+ (or depth 0)))))))

(defun ffl--truth (expr env)
  "Interpret validated EXPR over an alist of true and false symbols."
  (if (symbolp expr)
      (let ((v (cdr (assq expr env))))
        (unless (memq v '(true false)) (ffl--fail "No valuation for %s" expr))
        v)
    (let* ((vs (mapcar (lambda (x) (eq 'true (ffl--truth x env))) (cdr expr)))
           (a (car vs)) (b (cadr vs)))
      (if (pcase (car expr)
            ((or 'not 'N) (not (memq t vs)))
            ('and (not (memq nil vs)))
            ('or (memq t vs))
            ('implies (or (not a) b))
            ('iff (eq a b)))
          'true 'false))))

(defun my/logic-eval (expr env)
  "Apply the finite truth function EXPR to a complete valuation ENV."
  (dolist (id (ffl--deps expr))
    (unless (= (cl-count id env :key #'car) 1)
      (ffl--fail "Expected one assignment for %s" id)))
  (ffl--truth expr env))

(defun my/logic-table (expr)
  "Return (COLUMNS ROWS) for up to eight proposition names."
  (let* ((ids (ffl--deps expr)) (n (length ids)) rows)
    (when (> n 8) (ffl--fail "At most eight table columns plus result"))
    (dotimes (i (ash 1 n))
      (let ((vs (cl-loop for bit downfrom (1- n) to 0
                         collect (if (/= 0 (logand i (ash 1 bit))) 'true 'false))))
        (push (append vs (list (ffl--truth expr (cl-pairlis ids vs)))) rows)))
    (list (append ids '(result)) (nreverse rows))))

;; 1, 2 and 4. A definition is data. Only trusted, explicitly named files load.
(defvar ffl--skills (make-hash-table :test 'eq))
(defconst ffl--files '((logical-reasoning . "skills/logical-reasoning/skill.el")))

(defun ffl--decls (rows)
  (let (seen)
    (unless (and (consp rows) (proper-list-p rows)) (ffl--fail "Missing declarations"))
    (dolist (row rows)
      (unless (and (consp row) (proper-list-p row) (ffl--id (car row))
                   (not (memq (car row) seen)))
        (ffl--fail "Invalid or duplicate declaration"))
      (push (car row) seen))))

(defun my/logic-register (name version objects relations agents claims goals)
  "Validate a closed skill, including types and backward references, then install."
  (ffl--id name)
  (unless (and (integerp version) (> version 0)) (ffl--fail "Bad version"))
  (mapc #'ffl--decls (list objects relations agents claims))
  (dolist (o objects)
    (unless (and (= 2 (length o)) (ffl--id (cadr o))) (ffl--fail "Bad object")))
  (dolist (a agents)
    (unless (cdr a) (ffl--fail "Missing capabilities"))
    (mapc #'ffl--id (cdr a)))
  (dolist (r relations)
    (unless (and (= 3 (length r)) (consp (cadr r)) (proper-list-p (cadr r))
                 (cl-every (lambda (ty) (memq ty (mapcar #'cadr objects))) (cadr r))
                 (cl-some (lambda (a) (memq (nth 2 r) (cdr a))) agents))
      (ffl--fail "Invalid relation %s" (car r))))
  (let (seen deps numbers atoms)
    (dolist (c claims)
      (let ((id (car c)) (num (cadr c)) (expr (nth 2 c)))
        (unless (and (= 3 (length c)) (stringp num)
                     (string-match-p "\\`[1-7]\\(?:\\.[0-9]+\\)?\\'" num)
                     (not (member num numbers)))
          (ffl--fail "Invalid or duplicate display number for %s" id))
        (push num numbers)
        (if (eq (car-safe expr) 'fact)
            (let ((rel (assq (cadr expr) relations)))
              (unless (and rel (proper-list-p expr)
                           (equal (cadr rel)
                                  (mapcar (lambda (o) (cadr (assq o objects))) (cddr expr))))
                (ffl--fail "Ill-typed fact %s" id))
              (when (member expr atoms) (ffl--fail "Duplicate elementary fact"))
              (push expr atoms)
              (push (list id) deps))
          (let ((ds (ffl--deps expr)))
            (unless (cl-every (lambda (d) (memq d seen)) ds)
              (ffl--fail "Unknown, forward or cyclic dependency of %s" id))
            (push (cons id ds) deps)))
        (push id seen)))
    (unless (and (consp goals) (proper-list-p goals)
                 (cl-every (lambda (g) (memq g seen)) goals))
      (ffl--fail "Unknown or missing goal"))
    (let ((old (gethash name ffl--skills))
          (spec (list :name name :version version :objects objects :relations relations
                      :agents agents :claims claims :goals goals :deps (nreverse deps))))
      (when (and old (not (equal spec old)) (<= version (plist-get old :version)))
        (ffl--fail "Increment skill version before changing %s" name))
      (puthash name (ffl--copy spec) ffl--skills)
      name)))

(defmacro my/def-logic-skill (name version objects relations agents claims goals)
  "Declare typed facts and formulas as literal data. See DSL_SPECIFICATION.md."
  (declare (indent 2))
  (cons 'my/logic-register
        (mapcar (lambda (x) (list 'quote x))
                (list name version objects relations agents claims goals))))

(defun my/logic-skill (name &optional reload)
  "Return an independent copy of NAME. RELOAD only an allowlisted local skill."
  (when (or reload (not (gethash name ffl--skills)))
    (let ((file (cdr (assq name ffl--files))) loaded)
      (unless file (ffl--fail "No executable skill %s" name))
      (let ((ffl--skills (make-hash-table :test 'eq)))
        (load (expand-file-name file my/config-directory) nil t t)
        (unless (gethash name ffl--skills) (ffl--fail "Missing definition"))
        (setq loaded (gethash name ffl--skills)))
      (my/logic-register
       name (plist-get loaded :version) (plist-get loaded :objects)
       (plist-get loaded :relations) (plist-get loaded :agents)
       (plist-get loaded :claims) (plist-get loaded :goals))))
  (ffl--copy (gethash name ffl--skills)))

;; 3 and 7. Tickets identify task generations. A role lease also pins a session.
(cl-defstruct (ffl--world (:constructor ffl--make))
  ticket spec source rev probe roles events states history plan publication
  (visits 0) (hits 0) (elapsed 0.0))

(defvar ffl--worlds (make-hash-table :test 'eq))
(defvar ffl--serial 0)

(defun ffl--ticket (task)
  (list task 'logic my/runtime--vm-id (cl-incf ffl--serial)))

(defun ffl--current (ticket &optional allow-stale)
  (let ((w (gethash (car-safe ticket) ffl--worlds)))
    (unless (and w (equal ticket (ffl--world-ticket w)))
      (ffl--fail "Expired or unknown task"))
    (when (and (not allow-stale) (ffl--world-probe w)
               (not (equal (ffl--world-rev w) (funcall (ffl--world-probe w)))))
      (ffl--fail "Source changed, advance the task"))
    (unless (and (eq w (gethash (car ticket) ffl--worlds))
                 (equal ticket (ffl--world-ticket w)))
      (ffl--fail "Task changed during probe"))
    w))

(defun my/logic-open (skill task source revision &optional probe)
  "Create an isolated TASK for SOURCE at REVISION. PROBE is a trusted revision reader."
  (ffl--id task)
  (let* ((spec (my/logic-skill skill))
         (w (ffl--make :ticket (ffl--ticket task) :spec spec :source (ffl--text source)
                       :rev (ffl--text revision) :probe probe)))
    (when (and probe (not (equal revision (funcall probe))))
      (ffl--fail "Source revision mismatch"))
    (when (gethash task ffl--worlds) (ffl--fail "Task already active"))
    (ffl--update w nil)
    (puthash task w ffl--worlds)
    (ffl--copy (ffl--world-ticket w))))

(defun my/logic-join (ticket role session)
  "Claim ROLE once. Retrying the same binding returns the same lease."
  (let* ((w (ffl--current ticket)) (roles (ffl--world-roles w))
         (bound (assq role roles)))
    (unless (assq role (plist-get (ffl--world-spec w) :agents))
      (ffl--fail "Undeclared role"))
    (setq session (ffl--text session))
    (if bound
        (unless (equal (cdr bound) session) (ffl--fail "Role already claimed"))
      (when (rassoc session roles) (ffl--fail "A session cannot cover two roles"))
      (push (cons role session) (ffl--world-roles w)))
    (ffl--copy (list ticket role session))))

(defun ffl--agent (lease &optional capability world)
  (let* ((w (or world (ffl--current (car-safe lease)))) (role (cadr lease))
         (binding (assq role (ffl--world-roles w))))
    (unless (and binding (equal (cdr lease) (list role (cdr binding)))
                 (or (not capability)
                     (memq capability (cdr (assq role (plist-get (ffl--world-spec w) :agents))))))
      (ffl--fail "Invalid lease or missing capability"))
    w))

(defun ffl--claim (w id)
  (or (assq id (plist-get (ffl--world-spec w) :claims))
      (ffl--fail "Outside this model: %s" id)))

(defun ffl--value (w id)
  (cdr (assq id (ffl--world-states w))))

(defun ffl--atom (w id)
  (let (truths refs observations hypotheses)
    (dolist (e (ffl--world-events w))
      (when (eq id (plist-get e :claim))
        (pcase (plist-get e :kind)
          ('confirmed
           (cl-pushnew (plist-get e :truth) truths)
           (push (plist-get e :id) refs))
          ('observation (setq observations t))
          ('hypothesis (setq hypotheses t)))))
    (list :truth (and (= (length truths) 1) (car truths))
          :state (cond ((cdr truths) 'conflict) (truths 'confirmed)
                       (observations 'observed) (hypotheses 'unverified)
                       ((eq (plist-get (ffl--value w id) :state) 'stale) 'stale)
                       (t 'unknown))
          :evidence refs)))

(defun ffl--derived (w expr deps)
  "Require unanimous evidence for every leaf, even for a tautology."
  (let (env flags refs)
    (dolist (id deps)
      (let ((v (ffl--value w id)))
        (push (cons id (plist-get v :truth)) env)
        (push (plist-get v :state) flags)
        (dolist (r (plist-get v :evidence)) (cl-pushnew r refs :test #'equal))))
    (let ((block (cl-find-if (lambda (s) (memq s flags))
                             '(conflict stale unknown unverified observed))))
      (list :truth (unless block (ffl--truth expr env)) :state (or block 'inferred)
            :evidence (nreverse refs)))))

(defun ffl--update (w changed)
  "Visit descendants of CHANGED in declaration order, or all for nil."
  (let* ((spec (ffl--world-spec w)) (dirty (list changed)) visited)
    (dolist (c (plist-get spec :claims))
      (let* ((id (car c)) (ds (cdr (assq id (plist-get spec :deps)))))
        (when (or (not changed) (eq id changed) (cl-intersection ds dirty))
          (setf (alist-get id (ffl--world-states w))
                (if ds (ffl--derived w (nth 2 c) ds) (ffl--atom w id)))
          (push id dirty)
          (push id visited)
          (cl-incf (ffl--world-visits w)))))
    (nreverse visited)))

(defun ffl--unpublish (w)
  (when (ffl--world-publication w)
    (my/runtime-release (ffl--world-publication w))
    (setf (ffl--world-publication w) nil)))

(defun my/logic-record (lease event id kind truth evidence)
  "Append a role-authorized attestation. EVENT is unique within a generation.
EVIDENCE is an artifact reference. A confirmation is an explicit attestation
by the authorized observer, not proof that the artifact is trustworthy."
  (let* ((start (float-time)) (w (ffl--agent lease))
         (expr (nth 2 (ffl--claim w id)))
         (rel (and (consp expr) (assq (cadr expr) (plist-get (ffl--world-spec w) :relations))))
         (_owner (ffl--agent lease (nth 2 rel) w))
         (prior (cl-find event (ffl--world-events w) :key (lambda (e) (plist-get e :id))
                         :test #'equal))
         (entry (list :id (ffl--text event) :claim id :kind kind :truth truth
                      :ref (ffl--text evidence) :role (cadr lease)
                      :session (ffl--text (nth 2 lease)))))
    (unless (and (eq (car-safe expr) 'fact) rel (memq truth '(true false))
                 (memq kind '(observation hypothesis confirmed)))
      (ffl--fail "Expected an elementary signed observation"))
    (cond
     (prior (unless (equal entry prior) (ffl--fail "Event ID conflict")) 'duplicate)
     (t
      (ffl--unpublish w)
      (push entry (ffl--world-events w))
      (prog1 (ffl--update w id)
        (cl-incf (ffl--world-elapsed w) (- (float-time) start)))))))

(defun ffl--picture (w ids)
  (let ((spec (ffl--world-spec w)))
    (ffl--copy
     (list :task (ffl--world-ticket w) :source (ffl--world-source w)
           :revision (ffl--world-rev w) :skill (plist-get spec :name)
           :version (plist-get spec :version)
           :claims
           (mapcar (lambda (id)
                     (let ((c (ffl--claim w id)))
                       (cons id (append (list :number (cadr c) :expr (nth 2 c)
                                              :deps (cdr (assq id (plist-get spec :deps))))
                                        (ffl--value w id)))))
                   (or ids (mapcar #'car (plist-get spec :claims))))))))

(defun my/logic-picture (lease &rest ids)
  "Project selected claims as detached data. No IDS means all claims."
  (ffl--picture (ffl--agent lease) ids))

(defun my/logic-compare (a b)
  "List differing IDs, comparing scope, formulas, status and evidence IDs."
  (let ((xs (plist-get a :claims)) (ys (plist-get b :claims)))
    (cl-remove-if
     (lambda (id)
       (and (cl-every (lambda (k) (equal (plist-get a k) (plist-get b k)))
                      '(:source :revision :skill :version))
            (equal (assq id xs) (assq id ys))))
     (delete-dups (append (mapcar #'car xs) (mapcar #'car ys))))))

(defun my/logic-evidence (lease id)
  "Inspect direct events and the supporting references of derived claims."
  (let* ((w (ffl--agent lease)) (refs (plist-get (ffl--value w id) :evidence)))
    (ffl--claim w id)
    (ffl--copy (cl-remove-if-not
                (lambda (e) (or (eq id (plist-get e :claim))
                                (member (plist-get e :id) refs)))
                (ffl--world-events w)))))

(defun my/logic-history (ticket)
  "Return previous snapshots, newest first. Historical claims are never live."
  (ffl--copy (ffl--world-history (ffl--current ticket t))))

(defun ffl--detach (w)
  (ffl--unpublish w)
  (when-let* ((plan (ffl--world-plan w)))
    (condition-case nil (my/plan-finish plan t) (user-error nil))
    (setf (ffl--world-plan w) nil)))

(defun my/logic-advance (ticket revision)
  "Archive the current generation and expire its workers, plans and publication."
  (let* ((w (ffl--current ticket t)) (probe (ffl--world-probe w)))
    (setq revision (ffl--text revision))
    (when (equal revision (ffl--world-rev w)) (ffl--fail "Same revision"))
    (when (and probe (not (equal revision (funcall probe)))) (ffl--fail "Wrong revision"))
    (ffl--current ticket t)
    (push (append (ffl--picture w nil) (list :events (ffl--world-events w)))
          (ffl--world-history w))
    (ffl--detach w)
    (setf (ffl--world-ticket w) (ffl--ticket (car ticket))
          (ffl--world-rev w) revision (ffl--world-roles w) nil (ffl--world-events w) nil)
    (dolist (v (ffl--world-states w))
      (unless (eq 'unknown (plist-get (cdr v) :state))
        (setcdr v (list :truth nil :state 'stale :evidence nil))))
    (ffl--update w nil)
    (ffl--copy (ffl--world-ticket w))))

(defun my/logic-close (ticket)
  "Cancel or finish a task and release its entire in-memory history."
  (let ((w (ffl--current ticket t)))
    (ffl--detach w)
    (remhash (car ticket) ffl--worlds)
    t))

(defun my/logic-plan (ticket steps)
  "Attach one existing plan workflow, fenced by this task's live source."
  (let* ((w (ffl--current ticket)) (h (ffl--copy ticket)))
    (when (ffl--world-plan w) (ffl--fail "Plan already attached"))
    (ffl--copy
     (setf (ffl--world-plan w)
           (my/plan-start
            (car h) (lambda () (ffl--world-rev (ffl--current h))) steps)))))

(defun ffl--version (w)
  (let ((s (ffl--world-spec w)) (print-level nil) (print-length nil))
    (prin1-to-string (list (plist-get s :name) (plist-get s :version)
                           (ffl--world-source w) (ffl--world-rev w)))))

(defun my/logic-publish (lease &rest ids)
  "Publish a projection of settled claims. Default to declared goals."
  (let* ((w (ffl--agent lease 'publish))
         (pic (ffl--picture w (or ids (plist-get (ffl--world-spec w) :goals)))))
    (unless (cl-every (lambda (r) (plist-get (cdr r) :truth)) (plist-get pic :claims))
      (ffl--fail "Unresolved claim"))
    (ffl--copy
     (setf (ffl--world-publication w)
           (my/runtime-publish (car (ffl--world-ticket w)) (ffl--version w)
                                         pic #'consp (ffl--world-publication w))))))

(defun my/logic-reuse (lease publication)
  "Read a verified picture across tasks without treating it as new evidence."
  (let* ((w (ffl--agent lease))
         (pic (my/runtime-fetch publication (ffl--version w)))
         (owner (ffl--current (plist-get pic :task))))
    (unless (and (equal publication (ffl--world-publication owner))
                 (equal (ffl--world-spec w) (ffl--world-spec owner))
                 (equal (ffl--world-source w) (ffl--world-source owner))
                 (equal (ffl--world-rev w) (ffl--world-rev owner)))
      (ffl--fail "Not a current logical publication"))
    (cl-incf (ffl--world-hits w))
    (ffl--copy pic)))

(defun my/logic-stats (task)
  "Return counts and observation cost, separate from model usage."
  (let ((w (gethash (if (stringp task) (intern-soft task) task) ffl--worlds)))
    (unless w (ffl--fail "Unknown task"))
    (list :events (length (ffl--world-events w)) :visits (ffl--world-visits w)
          :reuse (ffl--world-hits w) :record-ms (* 1000 (ffl--world-elapsed w)))))

(defun my/logic-measure (task &optional run-id)
  "Read local task metrics and optional single-session AI usage separately."
  (list :runtime (my/runtime-run 'logic-stats task)
        :tokens (when run-id (my/ai-usage-summary run-id))))

;; Explicit, local, inert evidence archives. No reader or replay of Lisp.
(defvar my/logic-directory
  (expand-file-name ".ai-usage/logic/" my/config-directory))

(defun ffl--archive-file (key)
  (unless (and (stringp key) (<= (length key) 80)
               (string-match-p "\\`[A-Za-z0-9_-]+\\'" key))
    (ffl--fail "Invalid archive key"))
  (expand-file-name (concat "world-" key ".json") my/logic-directory))

(defun ffl--archive-frame (pic events)
  (list :revision (plist-get pic :revision)
        :generation (prin1-to-string (plist-get pic :task))
        :claims
        (vconcat
         (mapcar
          (lambda (row)
            (let ((v (cdr row)))
              (list :id (symbol-name (car row)) :number (plist-get v :number)
                    :formula (prin1-to-string (plist-get v :expr))
                    :dependencies (vconcat (mapcar #'symbol-name (plist-get v :deps)))
                    :state (symbol-name (plist-get v :state))
                    :truth (or (and (plist-get v :truth) (symbol-name (plist-get v :truth))) :null)
                    :evidence (vconcat (plist-get v :evidence)))))
          (plist-get pic :claims)))
        :events (vconcat
                 (mapcar (lambda (e)
                           (let ((row (copy-sequence e)))
                             (dolist (k '(:claim :role :kind :truth))
                               (setf (plist-get row k) (symbol-name (plist-get row k))))
                             row))
                         (reverse events)))))

(defun my/logic-save (lease key)
  "Save explicit, local history under a new KEY. Includes session and evidence IDs."
  (let* ((print-length nil) (print-level nil)
         (w (ffl--agent lease 'publish)) (pic (ffl--picture w nil))
         (path (ffl--archive-file key))
         (frames (mapcar (lambda (prev) (ffl--archive-frame prev (plist-get prev :events)))
                         (reverse (ffl--world-history w))))
         (record (list :schema 1 :source (ffl--world-source w)
                       :task (symbol-name (car (ffl--world-ticket w)))
                       :skill (symbol-name (plist-get pic :skill)) :version (plist-get pic :version)
                       :goals (vconcat (mapcar #'symbol-name
                                              (plist-get (ffl--world-spec w) :goals)))
                       :frames (vconcat frames (list (ffl--archive-frame pic (ffl--world-events w))))))
         (coding-system-for-write 'utf-8-unix))
    (make-directory my/logic-directory t)
    (let ((tmp (make-temp-file (expand-file-name "save-" my/logic-directory))))
      (unwind-protect
          (progn
            (write-region (json-serialize record) nil tmp nil 'silent)
            (rename-file tmp path nil)
            key)
        (when (file-exists-p tmp) (delete-file tmp))))))

(defun my/logic-archive (key)
  "Read an untrusted historical JSON document. Never admit it as live evidence."
  (let ((path (ffl--archive-file key)))
    (when (file-symlink-p path) (ffl--fail "Archive links are unsupported"))
    (with-temp-buffer
      (let ((coding-system-for-read 'utf-8-unix)) (insert-file-contents path))
      (let ((doc (json-parse-string (buffer-string))))
        (unless (and (hash-table-p doc) (eq 1 (gethash "schema" doc))
                     (vectorp (gethash "frames" doc)))
          (ffl--fail "Bad archive"))
        doc))))

(defun my/logic-resume (key)
  "Read the latest historical task checklist from local archive KEY.
Return the task, source, skill version, revision and goal IDs when available.
List recorded conclusions under :revalidate and unresolved claims under
:pending. The checklist contains data only. It creates no live task."
  (let* ((doc (my/logic-archive key))
         (frames (gethash "frames" doc))
         (frame (and (> (length frames) 0) (aref frames (1- (length frames)))))
         (claims (and (hash-table-p frame) (gethash "claims" frame)))
         (goals (gethash "goals" doc)) revalidate pending)
    (unless (and (vectorp claims) (stringp (gethash "revision" frame))
                 (or (null goals) (and (vectorp goals) (seq-every-p #'stringp goals))))
      (ffl--fail "Bad archive checklist"))
    (seq-doseq (claim claims)
      (unless (hash-table-p claim) (ffl--fail "Bad archive claim"))
      (let* ((id (gethash "id" claim)) (truth (gethash "truth" claim))
             (state (gethash "state" claim)) (refs (gethash "evidence" claim)))
        (unless (and (stringp id) (stringp state)
                     (vectorp refs) (seq-every-p #'stringp refs)
                     (or (eq truth :null) (member truth '("true" "false"))))
          (ffl--fail "Bad archive claim"))
        (if (eq truth :null)
            (push (list :id id :state state) pending)
          (push (list :id id :truth truth :evidence (append refs nil)) revalidate))))
    (list :task (gethash "task" doc) :source (gethash "source" doc)
          :skill (gethash "skill" doc) :version (gethash "version" doc)
          :revision (gethash "revision" frame) :goals (append goals nil)
          :revalidate (nreverse revalidate) :pending (nreverse pending))))

(my/runtime-register 'logic-stats "Logical task metrics [task]"
                              #'my/logic-stats)
(provide 'agent-logic)
;;; agent-logic.el ends here
