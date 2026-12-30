;;; agent-runtime-tree.el --- Browse the live logical runtime -*- lexical-binding: t; -*-

(require 'agent-logic-view)
(require 'agent-runtime-work)
(defvar ffp--cache)

(declare-function romacs-agent-sessions "romacs-agent-session")
(declare-function romacs-agent-id "romacs-agent-session" (session))
(declare-function romacs-agent-state "romacs-agent-session" (session))
(declare-function romacs-agent-harness "romacs-agent-session" (session))

(defface fatfingererr/runtime-tree-definition
  '((t (:inherit font-lock-type-face :weight bold)))
  "Face for explicitly typed definitions in the Runtime Tractatus."
  :group 'faces)

;; Each node has a stable local key, a single-line label, children and an optional face.
;; Never store a world, session, buffer or publication payload in a view.
(defun ffl-tree--node (key label &optional children face)
  (list key (replace-regexp-in-string "[[:cntrl:]]" " " (substring-no-properties label))
        children face))

(defun ffl-tree--group (key title rows)
  (ffl-tree--node key (format "%s  [%d]" title (length rows)) rows))

(defun ffl-tree--names (table)
  (sort (hash-table-keys table) #'string<))

(defun ffl-tree--values (rows)
  (cl-loop for row in rows for i from 1 collect
           (ffl-tree--node i (format "%s" row))))

(defun ffl-tree--table (expr)
  (pcase-let ((`(,cols ,rows) (fatfingererr/logic-table expr)))
    (ffl-tree--node expr (format "%S" expr)
                    (ffl-tree--values
                     (mapcar (lambda (row) (mapconcat #'symbol-name row "    "))
                             (cons cols rows))))))

(defun ffl-tree--skill (spec section)
  (let ((name (plist-get spec :name)) (v (plist-get spec :version)))
    (ffl-tree--node
     (list name v) (format "%s  v%s" name v)
     (pcase section
       ('space
        (list
         (ffl-tree--group
          'objects "Objects"
          (cl-loop for (id ty) in (plist-get spec :objects)
                   collect (ffl-tree--node id (format "%s  :  %s" id ty))))
         (ffl-tree--group
          'relations "Relations"
          (cl-loop for (id args cap) in (plist-get spec :relations)
                   collect (ffl-tree--node id (format "%s %S  requires %s" id args cap))))))
       ('formulas
        (cl-loop for (id num expr) in (sort (copy-sequence (plist-get spec :claims))
                                           (lambda (a b) (string< (cadr a) (cadr b))))
                 collect (ffl-tree--node
                          id (format "%-6s  %s  =  %S" num id expr)
                          (ffl-tree--values
                           (cdr (assq id (plist-get spec :deps)))))))
       ('roles
        (cl-loop for (id . caps) in (plist-get spec :agents)
                 collect (ffl-tree--node id (format "%s  %S" id caps))))))))

(defun ffl-tree--claim (w id)
  (let* ((v (ffl--value w id)) (ds (cdr (assq id (plist-get (ffl--world-spec w) :deps))))
         (refs (plist-get v :evidence)))
    (ffl-tree--node
     id (format "%s  %s  [%s]" id (or (plist-get v :truth) "unresolved") (plist-get v :state))
     (append (when ds (list (ffl-tree--node 'deps (format "Requires  %S" ds))))
             (when refs (list (ffl-tree--node 'refs (format "Evidence  %S" refs))))))))

(defun ffl-tree--world (w section)
  (let* ((h (ffl--world-ticket w)) (spec (ffl--world-spec w))
         (claims (plist-get spec :claims))
         (rows
          (pcase section
            ('world
             (list (ffl-tree--node 'source (format "Source  %s" (ffl--world-source w)))
                   (ffl-tree--node 'revision (format "Revision  %s" (ffl--world-rev w)))
                   (ffl-tree--node 'contract (format "Skill  %s v%d" (plist-get spec :name)
                                                    (plist-get spec :version)))
                   (ffl-tree--group
                    'history "Previous generations"
                    (cl-loop for pic in (ffl--world-history w)
                             collect (ffl-tree--node
                                      (plist-get pic :task)
                                      (format "Revision  %s" (plist-get pic :revision))
                                      (cl-loop for (id . val) in (plist-get pic :claims)
                                               collect (ffl-tree--node
                                                        id (format "%s  %s  [%s]" id
                                                                   (or (plist-get val :truth) "unresolved")
                                                                   (plist-get val :state)))))))))
            ('facts
             (cl-loop for e in (ffl--world-events w)
                      collect (ffl-tree--node
                               (plist-get e :id)
                               (format "%s  %s  %s  [%s]" (plist-get e :id)
                                       (plist-get e :claim) (plist-get e :truth) (plist-get e :kind))
                               (ffl-tree--values
                                (list (format "Observer  %s / %s" (plist-get e :role)
                                              (plist-get e :session))
                                      (format "Reference  %s" (plist-get e :ref)))))))
            ('picture
             (list (ffl-tree--group
                    'roles "Role bindings"
                    (cl-loop for (role . session) in (ffl--world-roles w)
                             collect (ffl-tree--node role (format "%s  %s" role session))))
                   (ffl-tree--group 'claims "Recorded picture"
                                    (mapcar (lambda (c) (ffl-tree--claim w (car c))) claims))
                   (ffl-tree--node 'hits (format "Verified fetches  %d" (ffl--world-hits w)))))
            ('derived
             (cl-loop for (id . ds) in (plist-get spec :deps) when ds
                      collect (ffl-tree--claim w id)))
            ('goals (mapcar (lambda (id) (ffl-tree--claim w id)) (plist-get spec :goals)))
            ('limits
             (cl-loop for (id) in claims unless (plist-get (ffl--value w id) :truth)
                      collect (ffl-tree--claim w id))))))
    (when rows
      (ffl-tree--node h (format "%s  /  generation %d" (car h) (car (last h))) rows))))

(defun ffl-tree--sessions (worlds)
  "List session metadata without reading titles, messages or provider data."
  (when (fboundp 'romacs-agent-sessions)
    (cl-loop for s in (romacs-agent-sessions) for id = (romacs-agent-id s)
             unless (cl-some (lambda (w) (rassoc id (ffl--world-roles w))) worlds)
             collect (ffl-tree--node id (format "%s  [%s]  %s" (romacs-agent-harness s)
                                               (romacs-agent-state s) id)))))

(defun ffl-tree--plans (worlds attached)
  (cl-loop for name in (ffl-tree--names fatfingererr/plan--active)
           for plan = (gethash name fatfingererr/plan--active)
           for h = (fatfingererr/plan-handle plan)
           when (eq attached (cl-some (lambda (w) (equal h (ffl--world-plan w))) worlds))
           collect (ffl-tree--node
                    h (format "%s  /  %d pending, %d completed" name
                              (length (fatfingererr/plan-pending plan))
                              (length (fatfingererr/plan-results plan)))
                    (cl-loop for step in (fatfingererr/plan-pending plan)
                             collect (ffl-tree--node (car step) (format "Step  %s" (car step)))))))

;; Avoid reading symbol values or resolving autoloads. Index the remaining
;; namespace only on demand and bound the number of siblings on each page.
(defun ffl-tree--pages (names)
  (if (<= (length names) 80)
      (mapcar (lambda (s) (ffl-tree--node s (symbol-name s))) names)
    (let ((size (max 80 (ceiling (length names) 80))) pages)
      (while names
        (let ((part (cl-loop repeat size while names collect (pop names))))
          (push (ffl-tree--node
                 (car part) (format "%s ... %s  [%d]" (car part) (car (last part)) (length part))
                 (lambda () (ffl-tree--pages part))) pages)))
      (nreverse pages))))

(defun ffl-tree--symbols (mapped)
  (let (local funcs vars)
    (mapatoms
     (lambda (s)
       (when (and (or (fboundp s) (boundp s)) (not (keywordp s)))
         (cond ((memq s mapped))
               ((string-prefix-p "fatfingererr/" (symbol-name s)) (push s local))
               (t (when (fboundp s) (push s funcs))
                  (when (boundp s) (push s vars)))))))
    (cl-loop for (id title xs) in (list (list 'local "Configuration" local)
                                        (list 'funcs "Function bindings" funcs)
                                        (list 'vars "Variable bindings" vars))
             collect (let ((items xs))
                       (ffl-tree--node id (format "%s  [%d]" title (length items))
                                       (when items (lambda () (ffl-tree--pages
                                                               (sort items #'string<)))))))))

(defconst ffl-tree--api
  '((1 logic-open logic-advance logic-history logic-close logic-save logic-archive)
    (2 logic-record logic-evidence logic-check-module-v1)
    (3 logic-join logic-picture logic-compare logic-publish logic-reuse)
    (4 define-logical-skill logic-register logic-skill)
    (5 logic-eval logic-table)
    (6 logic-plan plan-start plan-next plan-commit plan-define)
    (7 logic-stats logic-measure))
  "Explicit connections between chapter numbers and public operations.")

(defun ffl-tree--ops (n)
  (cl-loop for short in (cdr (assq n ffl-tree--api))
           for sym = (intern-soft (format "fatfingererr/%s" short))
           when (and sym (fboundp sym)) collect sym))

(defun ffl-tree--chapter (n title &rest rows)
  (ffl-tree--node n (format "%d  %s" n title)
                  (append rows (list (ffl-tree--group 'api "Lisp operations"
                                                      (ffl-tree--values (ffl-tree--ops n)))))))

(defun ffl-tree--publication (handle)
  "Describe a retained publication without probing the project."
  (let ((label (format "%s  /  publication %s" (car handle) (nth 2 handle))))
    (when (boundp 'ffp--cache)
      (maphash
       (lambda (key meta)
         (when (equal handle (plist-get meta :handle))
           (setq label
                 (format "snapshot: %s / %s / %.12s / %d rows / %d hits / publication %s"
                         (file-name-nondirectory (directory-file-name (cadr key)))
                         (car key) (plist-get meta :revision) (plist-get meta :size)
                         (plist-get meta :hits) (nth 2 handle)))))
       ffp--cache))
    (ffl-tree--node handle label)))

(defun ffl-tree--snapshot ()
  "Collect recorded metadata. Never call a source probe, observer or report."
  (let* ((ws (mapcar (lambda (k) (gethash k ffl--worlds)) (ffl-tree--names ffl--worlds)))
         (specs (mapcar (lambda (k) (gethash k ffl--skills)) (ffl-tree--names ffl--skills)))
         (mapped (cl-loop for i from 1 to 7 append (ffl-tree--ops i)))
         (fs (sort (copy-sequence features) #'string<)))
    (dolist (w ws) (cl-pushnew (ffl--world-spec w) specs :test #'equal))
    (cl-flet ((tasks (id title)
                (ffl-tree--group id title (delq nil (mapcar (lambda (w) (ffl-tree--world w id)) ws))))
              (contracts (id title)
                (ffl-tree--group id title (mapcar (lambda (s) (ffl-tree--skill s id)) specs))))
      (list
       (ffl-tree--chapter
        1 "World"
        (tasks 'world "1.1  Task worlds")
        (ffl-tree--group
         'published "1.11  Shared publications"
         (cl-loop for name in (ffl-tree--names fatfingererr/runtime--objects)
                  for h = (car (gethash name fatfingererr/runtime--objects))
                  collect (ffl-tree--publication h))))
       (ffl-tree--chapter 2 "Facts, objects and states of affairs"
                          (contracts 'space "2.01  Logical spaces")
                          (tasks 'facts "2.04  Evidence by task"))
       (ffl-tree--chapter 3 "Thought and logical picture"
                          (tasks 'picture "3.01  Projections and agents"))
       (ffl-tree--chapter
        4 "Propositions"
        (contracts 'formulas "4.01  Formulas and dependencies")
        (ffl-tree--group 'available "Available on disk, not loaded"
                         (cl-loop for (name . file) in ffl--files
                                  unless (gethash name ffl--skills)
                                  collect (ffl-tree--node name file))))
       (ffl-tree--chapter
        5 "Truth functions"
        (tasks 'derived "5.01  Inferred claims by task")
        (ffl-tree--group 'tables "5.101  Classical truth tables"
                         (mapcar #'ffl-tree--table '((not a) (and a b) (or a b)
                                                     (implies a b) (iff a b)))))
       (ffl-tree--chapter
        6 "General form of propositions"
        (ffl-tree--group 'joint "6.001  Joint negation" (mapcar #'ffl-tree--table '((N a) (N a b))))
        (tasks 'goals "Goals by task")
        (ffl-tree--group 'plans "Attached plans" (ffl-tree--plans ws t)))
       (ffl-tree--chapter
        7 "Limits of language"
        (contracts 'roles "Declared capabilities")
        (tasks 'limits "Tasks with unresolved claims"))
       (ffl-tree--node
        'others "Others"
        (list (ffl-tree--group 'sessions "Sessions without a role" (ffl-tree--sessions ws))
              (ffl-tree--group 'plans "Independent plans" (ffl-tree--plans ws nil))
              (ffl-tree--group 'reports "Registered reports"
                               (cl-loop for (id desc) in (fatfingererr/runtime-index)
                                        collect (ffl-tree--node id (format "%s  %s" id desc))))
              (ffl-tree--node 'features (format "Loaded features  [%d]" (length fs))
                              (lambda () (ffl-tree--pages fs)))
              (ffl-tree--node 'symbols "Other Lisp bindings"
                              (lambda () (ffl-tree--symbols mapped)))))))))

(defvar-local ffl-tree--roots nil)
(defvar-local ffl-tree--open nil)
(defvar-local ffl-tree--positions nil)
(defvar-local ffl-tree--stamp nil)

;; The default view shows attributed work. The full registry remains opt-in.
(defvar-local ffl-tree--scope 'ai)
(defvar-local ffl-tree--project nil "Exact project root for AI views, or nil for all.")

(defun ffw--selected-p (actor)
  (or (null ffl-tree--project) (equal ffl-tree--project (plist-get actor :project))))

(defun ffw--selected (events)
  (if (null ffl-tree--project) events
    (cl-remove-if-not (lambda (e) (ffw--selected-p (plist-get e :actor))) events)))

(defun ffw--short (s)
  (if (stringp s) (substring s 0 (min 8 (length s))) "?"))

(defun ffw--agent-label (a)
  (format "%s%s%s" (plist-get a :agent)
          (if-let* ((role (plist-get a :role))) (format "  [%s]" role) "")
          (if-let* ((parent (plist-get a :parent))) (format "  [parent %s]" (ffw--short parent)) "")))

(defun ffw--project-label (dir)
  (file-name-nondirectory (directory-file-name dir)))

(defun ffw--turn (a)
  (if (plist-get a :history)
      (format "recent input %s · %s" (plist-get a :turn) (ffw--short (plist-get a :input)))
    (format "%s · input: %s" (plist-get a :turn) (or (plist-get a :input) "?"))))

(defvar ffw--history-cache (make-hash-table :test 'equal))
(defvar ffw--history-gaps nil)
(defvar ffw--history-limit 16 "Maximum pages per session on explicit full inspection.")
(defvar ffw--history-unplaced 0)

(defun ffw--history-code (tool data aliases)
  "Extract only bounded syntax from historical inputs. Never execute log data."
  (let ((code (and (hash-table-p data) (gethash "code" data))))
    (when (and (stringp code) (not (ffw--excluded-code code)))
      (cond
       ((member tool '("mcp__romacs__romacs_eval" "romacs_eval"))
        (append '(:origin direct) (ffw--scan-safe code)))
       ((and (equal tool "exec") (> (length code) 65536))
        (clrhash aliases)
        '(:partial t))
       ((equal tool "exec")
        (let ((case-fold-search nil) (pos 0) literal possible js)
          (when (string-match-p "\\_<store[ \t]*(" code) (push '("store" . 1) js))
          (when (string-match-p "\\_<load[ \t]*(" code) (push '("load" . 1) js))
          ;; A direct bridge reference in JavaScript is still only a candidate.
          (when (string-match-p "tools\\.mcp__romacs__romacs_eval(\\s-*{\\s-*code\\s-*:" code)
            (setq possible t))
          ;; Only recognize a literal alias written in this bounded session run.
          (while (string-match "store(['\"]\\([-a-zA-Z0-9_]+\\)['\"],[ \t]*" code pos)
            (let ((key (match-string 1 code)))
              (setq pos (match-end 0))
              (remhash key aliases)
              (when (string-match-p "\\`[`'\"][^`'\"]*tools\\.mcp__romacs__romacs_eval("
                                    (substring code pos (min (length code) (+ pos 256))))
                (puthash key t aliases))))
          (setq pos 0)
          (while (string-match "eval(load(['\"]\\([-a-zA-Z0-9_]+\\)['\"]))([ \t]*" code pos)
            (let ((key (match-string 1 code)))
              (setq pos (match-end 0))
              (when (gethash key aliases)
                (setq possible t)
                (when (and (< pos (length code)) (memq (aref code pos) '(?` ?\" ?\')))
                  (when-let* ((end (cl-position (aref code pos) code :start (1+ pos))))
                    (setq literal (substring code (1+ pos) end)))))))
          (when (or possible js)
            (append (list :origin (and possible 'candidate) :js js
                          :opaque (and possible (not literal)))
                    (when literal
                      ;; Treat interpolation as opaque. Do not resolve helpers.
                      (ffw--scan-safe
                       (replace-regexp-in-string "${[^{}]*}" "placeholder" literal)))))))))))

(defun ffw--history-rows (actor events &optional aliases)
  "Use exact call IDs inside a session and retain no code or outputs."
  (let ((calls (make-hash-table :test 'equal)) (seq 0)
        (aliases (or aliases (make-hash-table :test 'equal)))
        (model "Model not recorded") turn rows)
    (dolist (e events)
      (pcase (plist-get e :type)
        ((or 'input 'arrival)
         (setq turn (list :history t :turn (cl-incf seq) :input (plist-get e :uuid)
                          :model model :project (plist-get actor :project)
                          :agent (plist-get actor :agent) :session (plist-get actor :session)
                          :role (plist-get actor :role) :parent (plist-get actor :parent))))
        ('meta (when-let* ((m (plist-get e :model)))
                 (setq model m)
                 (when turn (setq turn (plist-put (copy-sequence turn) :model m)))))
        ('done (setq turn nil))
        ('tool
         (let ((id (plist-get e :id)) (state (plist-get e :state)))
           (when id
             (cond
              ((eq state 'started)
               (remhash id calls)
               (if (not turn) (cl-incf ffw--history-unplaced)
                 (let* ((name (or (plist-get e :name) "Tool"))
                        (data (plist-get e :input))
                        (code (and (hash-table-p data) (gethash "code" data))))
                   (if (and (stringp code) (ffw--excluded-code code))
                       (when (equal name "exec") (clrhash aliases))
                     (let ((row (append (list :serial (list 'history (plist-get actor :session) id)
                                              :actor turn :name name :type 'tool-call
                                              :action "Started / outcome unknown")
                                        (ffw--history-code name data aliases))))
                       (puthash id row calls)
                       (push row rows))))))
              ((gethash id calls)
               (setf (plist-get (gethash id calls) :action) (format "%s" state))
               (remhash id calls))))))))
    rows))

(defun ffw--read-pages (actor run)
  "Page backward through one bounded run. Strip non-tool content immediately."
  (let* ((budget '(440 3145728 8388608))
         (page (romacs-agent-history-open-run run budget)) (h (cdr page))
         (left ffw--history-limit) (ffw--history-unplaced 0) rows)
    (unwind-protect
        (progn
          (while page
            (dolist (e (reverse (car page)))
              (pcase (plist-get e :type)
                ((or 'input 'arrival) (push (list :type (plist-get e :type) :uuid (plist-get e :uuid)) rows))
                ('done (push '(:type done) rows))
                ('meta (when (plist-get e :model) (push e rows)))
                ('tool
                 (push (list :type 'tool :id (plist-get e :id) :name (plist-get e :name)
                             :state (plist-get e :state) :input (plist-get e :input)) rows))))
            (cl-decf left)
            (setq page (when (and (cdr page) (> left 0))
                         (romacs-agent-history-page (plist-get run :harness) h budget t))))
          (let ((result (ffw--history-rows actor rows)))
            (list result (or (zerop left) (> ffw--history-unplaced 0)))))
      (when h (romacs-agent-history-close h)))))

(defun ffw--run-stamp (run)
  (mapcar (lambda (p)
            (let ((a (file-attributes (if (consp p) (car p) p))))
              (list p (file-attribute-size a) (file-attribute-modification-time a))))
          (plist-get run :paths)))

(defun ffw--recent ()
  "Refresh bounded activity for eligible projects. Cache metadata only."
  (setq ffw--history-gaps nil)
  (let ((left 8) rows live)
    (when (and (fboundp 'romacs-agent-history-open-run) (fboundp 'romacs-agent-segments))
      (dolist (s (romacs-agent-sessions))
        (when-let* ((a (ignore-errors (ffw--session s))) (selected (ffw--selected-p a)))
          (cond
           ((or (<= left 0) (not (romacs-agent-segments s))) (push 'missing ffw--history-gaps))
           (t
            (cl-decf left)
            (condition-case nil
                (let* ((runs (romacs-agent-history-segment-plan s t))
                       (run (car (last runs))) (id (plist-get a :session))
                       (stamp (list (plist-get a :project) (plist-get run :harness)
                                    (ffw--run-stamp run)))
                       (cached (gethash id ffw--history-cache)))
                  (unless (eq (plist-get run :kind) 'paged) (error "No paged history"))
                  (push id live)
                  (unless (equal stamp (car cached))
                    (setq cached (cons stamp (ffw--read-pages a run)))
                    (puthash id cached ffw--history-cache))
                  (when (or (cdr runs) (nth 2 cached)) (push 'partial ffw--history-gaps))
                  (setq rows (append (cadr cached) rows)))
              (error (push 'unavailable ffw--history-gaps))))))))
    (dolist (id (hash-table-keys ffw--history-cache))
      (unless (member id live) (remhash id ffw--history-cache)))
    rows))

(defun ffw--group-by (events key render)
  "Group EVENTS by exact identity, preserving most recent activity first."
  (let ((groups (make-hash-table :test 'equal)) order)
    (dolist (e events)
      (let ((k (funcall key e)))
        (unless (gethash k groups) (push k order))
        (push e (gethash k groups))))
    (mapcar (lambda (k) (funcall render k (nreverse (gethash k groups)))) (nreverse order))))

(defvar ffw--related nil)

(defun ffw--contract-key (key)
  (cond ((eq (car-safe key) 'contract) key)
        ((eq (car-safe (car-safe key)) 'contract) (car key))))

(defun ffw--domain-path (e)
  "Return structured parent keys. Never split paths or names on slashes."
  (let* ((key (plist-get e :key)) (contract (ffw--contract-key key)))
    (cond
     (contract
      (let ((s (cadr contract)))
        (list (list (list :contract s) (format "skill: %s" s))
              (list contract (format "version: %s" (nth 2 contract))))))
     ((and (consp key) (eq (cadr key) 'logic) (nth 3 key))
      (list (list (list :task (car key) (nth 2 key)) (format "task: %s" (car key)))
            (list key (format "generation: %s" (nth 3 key))))))))

(defun ffw--item-name (e)
  "Remove only a known structural prefix from retained event labels."
  (let* ((key (plist-get e :key)) (name (plist-get e :name))
         (contract (ffw--contract-key key)))
    (cond
     ((and contract (eq key contract)) "Registration")
     (contract (string-remove-prefix (format "%s v%s / " (cadr contract) (nth 2 contract)) name))
     ((and (consp key) (eq (cadr key) 'logic) (nth 3 key))
      (let ((prefix (format "%s / generation %s" (car key) (nth 3 key))))
        (if (equal prefix name)
            (pcase (plist-get e :type)
              ('defworld "World") ('defpicture "Picture") ('defagent "Agent") (_ name))
          (string-remove-prefix (concat prefix " / ") name))))
     (t name))))

(defun ffw--nested (events &optional depth)
  "Group domain EVENTS under their project, then task or skill and revision."
  (apply #'append
         (ffw--group-by
          events
          (lambda (e)
            (if depth (nth depth (ffw--domain-path e))
              (let ((project (plist-get (plist-get e :actor) :project)))
                (list (list :project project) (format "project: %s" (ffw--project-label project))))))
          (lambda (part rows)
            (if part
                (list (ffl-tree--node (car part) (cadr part)
                                      (ffw--nested rows (if depth (1+ depth) 0))))
              (ffw--artifacts rows))))))

(defun ffw--related-key (e)
  "Keep distinct claims on the same ticket separate, but link plan workers."
  (let ((key (plist-get e :key)))
    (if (and (consp key) (eq (cadr key) 'logic) (nth 3 key))
        (list key (plist-get e :type) (plist-get e :name))
      key)))

(defun ffw--origin-row (e)
  "Nest attribution beneath the event. The session view already provides it."
  (let* ((action (ffw--action-label e))
         (parts (if (string-match-p "\\`\\(Opened\\|Advanced\\|Defined for \\|true \\[\\|false \\[\\|unresolved \\[\\)" action)
                    (split-string action " / ") (list action)))
         (args (plist-get e :args))
         (links (and ffw--related (gethash (ffw--related-key e) ffw--related))))
    (ffl-tree--node
     (plist-get e :serial)
     (format "event: %s%s" (car parts) (if args (format " %S" args) ""))
     (append
      (ffl-tree--values (cdr parts))
      (cond
       ((not ffw--related)
        (ffw--flow (list e) (if (eq ffl-tree--scope 'diagnostics)
                                '(:project :agent :session :model :turn)
                              '(:agent :session :model :turn)) t))
       ((cdr links)
        (list (ffl-tree--node
               'related "Related events"
               (lambda ()
                 (let ((ffw--related nil))
                   (mapcar #'ffw--origin-row links)))))))))))

(defun ffw--action-label (e)
  (let ((n (or (plist-get e :count) 1)))
    (concat (plist-get e :action) (if (> n 1) (format " x%d" n) ""))))

(defun ffw--definition-p (type)
  (string-match-p "\\`\\(?:cl-\\)?def" (format "%s" type)))

(defun ffw--typed-label (type name)
  (if (ffw--definition-p type) (format "%s  (%s)" name type)
    (format "%s: %s" type name)))

(defun ffw--artifacts (events)
  (ffw--group-by
   events (lambda (e) (list (plist-get e :key) (plist-get e :name) (plist-get e :type)))
   (lambda (id rows)
     (let* ((type (nth 2 id)) (e (car rows)) (name (ffw--item-name e))
            (kind (plist-get e :kind)) (gen (plist-get e :generation))
            (definition (ffw--definition-p type))
            (current (and kind (ffw--active (cadar id))))
            (binding (when (member type '(defmacro "defmacro" "cl-defmacro" "defun" "cl-defun"
                                          "defvar" "defvar-local" "defconst"))
                       (let ((s (intern-soft name)))
                         (if (and s (cond ((member type '(defmacro "cl-defmacro" "defmacro")) (macrop s))
                                          ((member type '("defun" "cl-defun")) (fboundp s))
                                          (t (boundp s))))
                             "  [bound now]" "  [unbound]")))))
       (ffl-tree--node id (if kind
                              (format "%s  (%s) (%s)  [v%s%s]%s"
                                      name kind type gen
                                      (if (eql gen (plist-get current :serial)) "" " retired")
                                      (if-let* ((doc (plist-get e :purpose))) (concat " — " doc) ""))
                            (format "%s%s" (ffw--typed-label type (concat name binding))
                                    (let ((state (plist-get e :action)))
                                      (if (string-match "\\`\\(true\\|false\\|unresolved\\) \\[[-a-z]+\\]" state)
                                          (concat "  " (match-string 0 state))
                                        ""))))
                       (mapcar #'ffw--origin-row rows)
                       (and definition 'fatfingererr/runtime-tree-definition))))))

(defun ffw--details (e)
  "Show the evidence for one call, with no source or result payload."
  (let ((task (plist-get e :task)))
    (ffl-tree--values
     (append
      (when (and (plist-get e :eval) (numberp (plist-get e :ms)))
        (list (format "evaluation: E%d / %.2f ms" (plist-get e :eval) (plist-get e :ms))))
      (when (plist-get e :parent) (list (format "parent evaluation: E%d" (plist-get e :parent))))
      (when task (list (format "task: %s / generation: %s" (car task) (car (last task)))))
      (cl-loop for (kind . n) in (plist-get e :syntax)
               collect (ffw--typed-label kind (format "Present in source x%d" n)))
      (cl-loop for (kind . state) in (plist-get e :observed)
               collect (ffw--typed-label kind (format "Observed / %s" state)))
      (when (or (plist-get e :partial) (plist-get e :opaque))
        (list "limit: Partial syntax scan"))))))

(defun ffw--actions (events)
  (ffw--group-by
   events (lambda (e) (if (eq (plist-get e :type) 'tool-call)
                          (list 'tool (plist-get e :name) (plist-get e :action) (plist-get e :origin))
                        (plist-get e :serial)))
   (lambda (id rows)
     (let ((e (car rows)))
       (ffl-tree--node
        id (ffw--typed-label
            (plist-get e :type)
            (format "%s%s  /  %s%s" (plist-get e :name)
                   (cond ((plist-get e :kind)
                          (format "  (%s) [v%s]" (plist-get e :kind) (plist-get e :generation)))
                         ((eq (plist-get e :origin) 'candidate) " / possible nested Lisp")
                         ((plist-get e :eval) (format " / E%d" (plist-get e :eval))) (t ""))
                    (ffw--action-label e) (if (cdr rows) (format " x%d" (length rows)) "")))
        (cond
         ((cdr rows)
          (cl-loop for r in rows for i from 1
                   collect (ffl-tree--node (plist-get r :serial)
                                           (format "tool-call: Occurrence %d" i)
                                           (ffw--details r))))
         (t (ffw--details e))))))))

(defun ffw--flow (events levels &optional origin)
  (if (null levels)
      (cond (origin nil) (ffw--related (ffw--nested events 0)) (t (ffw--actions events)))
    (let ((level (car levels)))
      (ffw--group-by
       events
       (lambda (e)
         (let ((a (plist-get e :actor)))
           (pcase level
             (:agent (list (plist-get a :agent) (plist-get a :role) (plist-get a :parent)))
             (:turn (list (plist-get a :history) (plist-get a :turn) (plist-get a :input)))
             (_ (plist-get a level)))))
       (lambda (id rows)
         (let* ((a (plist-get (car rows) :actor))
                (label (pcase level
                         (:project (ffw--project-label id)) (:agent (ffw--agent-label a))
                         (:turn (ffw--turn a)) (_ id))))
           (ffl-tree--node (list level id)
                           (format "%s: %s" (substring (symbol-name level) 1) label)
                           (ffw--flow rows (cdr levels) origin))))))))

(defun ffw--sessions ()
  (when (fboundp 'romacs-agent-sessions)
    (cl-loop for s in (romacs-agent-sessions)
             for a = (ignore-errors (ffw--session s))
             when (and a (ffw--selected-p a)) collect
             (ffl-tree--node
              (plist-get a :session)
              (format "session: %s / %s / %s  [%s]"
                      (ffw--project-label (plist-get a :project))
                      (ffw--agent-label a) (ffw--short (plist-get a :session))
                      (romacs-agent-state s))
              (list (ffl-tree--node 'model (format "current model: %s" (plist-get a :model)))
                    (ffl-tree--node 'turns (format "turns: %s completed" (romacs-agent-turns s))))))))

(defvar-local ffw--summary nil)

(defun ffw--activity-counts (live history events)
  (let ((published (make-hash-table :test 'equal)) (reuse (make-hash-table :test 'equal))
        (defs 0))
    (dolist (e (reverse events))
      (let ((who (plist-get (plist-get e :actor) :session))
            (key (plist-get e :key)) (op (plist-get e :action)))
        (cond
         ((equal op "Published") (puthash key who published))
         ((and (equal op "Fetched") (gethash key published)
               (not (equal who (gethash key published))))
          (puthash (list key who) t reuse))
         ((or (string-prefix-p "Defined" op) (equal op "Registered")) (cl-incf defs)))))
    (list :live (length live) :definitions defs :reuse (hash-table-count reuse)
          :direct (cl-count 'direct history :key (lambda (e) (plist-get e :origin)))
          :candidates (cl-count 'candidate history :key (lambda (e) (plist-get e :origin))))))

(defun ffw--activity-nodes (live history)
  "Summarize syntax by source and project without conflating it with execution."
  (let ((groups (make-hash-table :test 'equal)) result)
    (cl-labels
        ((add (chapter label type e &optional count)
           (let ((id (list chapter label type (plist-get (plist-get e :actor) :project))))
             (push (cons (or count 1) e) (gethash id groups)))))
      (dolist (e (append live history))
        (let* ((origin (plist-get e :origin)) (actual (eq (plist-get e :type) 'evaluation))
               (source (cond (actual "Live") ((eq origin 'direct) "History") (t "Possible wrapper"))))
          (when (or actual origin)
            (add 1 (cond (actual (format "Live / %s" (plist-get e :action)))
                         ((eq origin 'direct) "History / direct Romacs tool")
                         (t "History / possible nested Lisp"))
                 (if actual 'evaluation 'tool-call) e)
            (dolist (pair (plist-get e :syntax))
              (add (cdr (assoc (car pair) ffw--forms)) (concat source " / present in source")
                   (car pair) e (cdr pair)))
            (dolist (pair (plist-get e :observed))
              (add (if (eq (cdr pair) 'rejected) 7 2)
                   (format "Observed / %s" (cdr pair)) (car pair) e)))
          (when (or (plist-get e :partial) (plist-get e :opaque))
            (add 7 "Partial syntax scan" 'limit e))
          (when (equal (plist-get e :action) "Started / outcome unknown")
            (add 7 "Missing tool outcome" 'limit e))
          (when (member (plist-get (plist-get e :actor) :model) '("Model not recorded" "Unknown model"))
            (add 7 "Missing model" 'limit e))
          (dolist (pair (plist-get e :js))
            (add 'others "Session-local JavaScript / present in source" (car pair) e))))
      (maphash
       (lambda (id entries)
         (pcase-let ((`(,chapter ,label ,type ,project) id))
           (let* ((total (cl-loop for item in entries sum (car item)))
                  (rows (mapcar #'cdr (nreverse entries)))
                  (node
                   (ffl-tree--node
                    id (ffw--typed-label type (format "%s / %s  [%d]" (ffw--project-label project) label total))
                    (ffw--group-by
                     rows (lambda (r) (plist-get r :actor))
                     (lambda (a es)
                       (ffl-tree--node
                        a (format "turn: %s / %s / %s / %s  [%d]"
                                  (ffw--agent-label a) (ffw--short (plist-get a :session))
                                  (plist-get a :model) (ffw--turn a) (length es))
                        (cl-loop for row in es for i from 1
                                 collect (ffl-tree--node
                                          (list (plist-get row :serial) i)
                                          (ffw--typed-label
                                           (plist-get row :type)
                                           (format "%s / %s"
                                                   (if (plist-get row :eval)
                                                       (format "Eval %s" (plist-get row :eval))
                                                     (format "Tool %d" i))
                                                   (plist-get row :action)))
                                          (ffw--details row)))))))))
             (push node (alist-get chapter result)))))
       groups))
    (dolist (row result)
      (setcdr row (sort (cdr row) (lambda (a b) (string< (cadr a) (cadr b))))))
    (push (ffl-tree--node
           'coverage (format "limit: Coverage / %s"
                             (if ffw--history-gaps "partial history" "latest available runs"))
           (ffl-tree--values
            (list (format "History window / %d sessions maximum, %d pages per run" 8 ffw--history-limit)
                  (format "Live retention / %d evaluations, %d skill events"
                          (ring-size ffw--activities) (ring-size ffw--events))
                  (format "Missing or partial runs / %d" (length ffw--history-gaps))
                  (format "Editor-wide dropped metadata / %d" ffw--missed)
                  (format "Editor-wide coverage counters / %S" ffw--coverage))))
          (alist-get 7 result))
    result))

(defun ffw--business-p (e)
  "Only explicit skill, logical contract and plan operations belong here."
  (or (plist-get e :kind)
      (memq (plist-get e :type)
            '(define-logical-skill defworld defobject defrelation deffact
              observation defagent defpicture defproposition defhypothesis
              defgoal defplan defmacro))))

(defun ffw--business-events ()
  "Keep active definitions visible even when their event has aged out."
  (let ((rows (cl-remove-if-not #'ffw--business-p (ring-elements ffw--events))))
    (maphash
     (lambda (_ e)
       (when (and (eq e (ffw--active (cadr (plist-get e :key)))) (not (memq e rows)))
         (push e rows)))
     ffw--domain)
    rows))

(defun ffw--claim-chapters (events)
  "Group prior evidence under each claim's latest chapter in newest-first EVENTS.
Preserve the recorded event and the chapter seen by its original session."
  (let ((latest (make-hash-table :test 'equal)))
    (mapcar
     (lambda (e)
       (let ((ticket (plist-get e :key)) (type (plist-get e :type)))
         (if (and (eq type 'defproposition) (consp ticket) (eq (cadr ticket) 'logic))
             (let* ((id (list (plist-get (plist-get e :actor) :project)
                              ticket (plist-get e :name)))
                    (chapter (plist-get e :chapter))
                    (current (or (gethash id latest) (puthash id chapter latest))))
               (if (eq current chapter) e
                 (plist-put (copy-sequence e) :chapter current)))
           e)))
     events)))

(defun ffw--business-tree (flow)
  "Project explicitly declared work without opening any tool logs."
  (let* ((rows (ffw--selected (ffw--business-events)))
         (events (if flow rows (ffw--claim-chapters rows)))
         (ffw--related (when flow (make-hash-table :test 'equal)))
         (actors (mapcar (lambda (e) (plist-get e :actor)) events))
         (sessions (delete-dups (mapcar (lambda (a) (plist-get a :session)) actors)))
         (reviewed (delete-dups (delq nil (mapcar (lambda (a) (plist-get a :source-session)) actors))))
         (ids (delete-dups
               (mapcar (lambda (e) (list (plist-get e :chapter) (plist-get (plist-get e :actor) :project)
                                         (plist-get e :key)
                                         (plist-get e :name) (plist-get e :type))) events))))
    (setq ffw--summary (list :artifacts (length ids) :sessions (length sessions)
                             :reviewed (length reviewed)))
    (if flow
        (progn
          (dolist (e events) (push e (gethash (ffw--related-key e) ffw--related)))
          (list (ffl-tree--node 1 "Domain work by project"
                                (ffw--flow events '(:project :agent :session :model :turn)))))
      (cl-loop
       for n from 1 to 7
       for title in '("World" "Facts, objects and states of affairs"
                      "Thought and logical picture" "Propositions" "Truth functions"
                      "General form of propositions" "Limits of language")
       for rows = (cl-remove-if-not (lambda (e) (eq (plist-get e :chapter) n)) events)
       for count = (cl-count n ids :key #'car)
       collect (ffl-tree--node n (format "%d  %s  [%d]" n title count)
                               (ffw--nested rows))))))

(defun ffw--diagnostics ()
  "Keep syntax, untyped operations and tool history apart from business work."
  (let* ((events (ffw--selected (ring-elements ffw--events)))
         (live (ffw--selected (ring-elements ffw--activities)))
         (recent (ffw--selected (ffw--recent))) (activity (ffw--activity-nodes live recent))
         (sessions (ffw--sessions))
         (other (cl-remove-if #'ffw--business-p events)))
    (setq ffw--summary (ffw--activity-counts live recent events))
    (list (ffl-tree--node 1 "Evaluator and tool activity"
                          (cl-loop for n in '(1 2 3 4 5 6 7 others)
                                   for title in '("Evaluations" "Operations" "Local syntax"
                                                  "Contracts" "Truth syntax" "Declarations"
                                                  "Coverage and limits" "JavaScript helpers")
                                   for rows = (alist-get n activity)
                                   when rows collect (ffl-tree--group (list 'syntax n) title rows)))
          (ffl-tree--group 'untyped "Other operations and bindings" (ffw--artifacts other))
          (ffl-tree--node 'history "Tool history by project"
                          (lambda () (ffw--flow (append live recent)
                                               '(:project :agent :session :model :turn))))
          (ffl-tree--group 'others "External sessions" sessions))))

(defun ffw--open-groups ()
  "Show definitions initially and leave their provenance collapsed."
  (cl-labels ((visit (node parent)
                (let ((key (car node)))
                  (when (or (integerp key)
                            (memq (car-safe key) '(:project :task :contract contract))
                            (and (consp key) (eq (cadr key) 'logic) (nth 3 key)))
                    (let ((path (cons key parent)))
                      (puthash path t ffl-tree--open)
                      (dolist (child (nth 2 node)) (visit child path)))))))
    (dolist (node ffl-tree--roots) (visit node nil))))

(defun ffl-tree--switch (scope)
  (setq ffl-tree--scope scope ffl-tree--open (make-hash-table :test 'equal))
  (puthash '(1) t ffl-tree--open)
  (fatfingererr/runtime-tree-refresh (eq scope 'ai))
  (ffl-tree--goto '(1)))

(defun fatfingererr/runtime-tree-flow ()
  "Switch between business definitions and their callers by session and turn."
  (interactive)
  (ffl-tree--switch (if (eq ffl-tree--scope 'flow) 'ai 'flow)))

(defun fatfingererr/runtime-tree-diagnostics ()
  "Toggle separate evaluator diagnostics and tool history."
  (interactive)
  (ffl-tree--switch (if (eq ffl-tree--scope 'diagnostics) 'ai 'diagnostics)))

(defun fatfingererr/runtime-tree-full ()
  "Toggle the complete registry, including configuration and editor bindings."
  (interactive)
  (ffl-tree--switch (if (eq ffl-tree--scope 'full) 'ai 'full)))


(defvar ffl-tree--button-map
  (let ((m (make-sparse-keymap)))
    (set-keymap-parent m button-map)
    m))

(dolist (key '("TAB" "<tab>" "RET" "<return>"))
  (define-key ffl-tree--button-map (kbd key) #'fatfingererr/runtime-tree-toggle))

(defun ffl-tree--path ()
  (get-text-property (line-beginning-position) 'ffl-path))

(defun ffw--project-options ()
  "Offer all recorded projects. Disambiguate matching directory names."
  (let* ((events (if (eq ffl-tree--scope 'diagnostics)
                     (append (ffw--business-events) (ring-elements ffw--events)
                             (ring-elements ffw--activities))
                   (ffw--business-events)))
         (roots (mapcar (lambda (e) (plist-get (plist-get e :actor) :project)) events)))
    (when (and (eq ffl-tree--scope 'diagnostics) (fboundp 'romacs-agent-sessions))
      (dolist (s (romacs-agent-sessions))
        (push (plist-get (ignore-errors (ffw--session s)) :project) roots)))
    (setq roots (delete-dups (delq nil roots)))
    (let ((names (mapcar #'ffw--project-label roots)))
      (sort (mapcar (lambda (root)
                      (let ((name (ffw--project-label root)))
                        (cons (if (> (cl-count name names :test #'equal) 1) root name) root)))
                    roots)
            (lambda (a b) (string< (car a) (car b)))))))

(defun ffl-tree--set-project (root)
  "Filter AI views by exact ROOT without changing any recorded facts."
  (setq ffl-tree--project root)
  (if (and root (eq ffl-tree--scope 'full))
      (ffl-tree--switch 'ai)
    (fatfingererr/runtime-tree-refresh)))

(defun fatfingererr/runtime-tree-project ()
  "Choose one project across all chapters, sessions and diagnostics."
  (interactive)
  (let* ((options (ffw--project-options))
         (current (car (rassoc ffl-tree--project options))))
    (unless options (user-error "No projects available"))
    (when-let* ((root (cdr (assoc (completing-read "Project: " options nil t nil nil current)
                                  options))))
      (ffl-tree--set-project root))))

(defun fatfingererr/runtime-tree-focus ()
  "Focus the project at point or choose one outside a project branch."
  (interactive)
  (if-let* ((root (cl-loop for key in (ffl-tree--path)
                           when (eq (car-safe key) :project) return (cadr key))))
      (ffl-tree--set-project root)
    (fatfingererr/runtime-tree-project)))

(defun fatfingererr/runtime-tree-all-projects ()
  "Clear the project filter in this tree."
  (interactive)
  (ffl-tree--set-project nil))

(defun ffl-tree--goto (path)
  "Restore PATH or its nearest visible ancestor."
  (while (and path (not (gethash path ffl-tree--positions))) (setq path (cdr path)))
  (goto-char (or (gethash path ffl-tree--positions) (gethash '(1) ffl-tree--positions))))

(defun ffl-tree--render (node parent)
  (let* ((path (cons (car node) parent)) (kids (nth 2 node))
         (open (and kids (gethash path ffl-tree--open))) (pos (point)))
    (puthash path pos ffl-tree--positions)
    (insert (make-string (* 2 (length parent)) ?\s))
    (let ((label (concat (cond (open "[-] ") (kids "[+] ") (t "    ")) (cadr node))))
      (if kids
          (insert-text-button
           label 'face (or (nth 3 node) (if parent 'font-lock-function-name-face 'bold))
           'keymap ffl-tree--button-map
           'follow-link t 'action (lambda (_) (ffl-tree--goto path)
                                    (fatfingererr/runtime-tree-toggle)))
        (insert (if (nth 3 node) (propertize label 'face (nth 3 node)) label))))
    (insert "\n")
    (add-text-properties pos (point) (list 'ffl-path path 'ffl-branch (and kids t)))
    (when open
      (when (functionp kids)
        (setq kids (funcall kids))
        (setf (nth 2 node) kids))
      (dolist (child kids) (ffl-tree--render child path)))))

(defun ffl-tree--draw (path)
  (let ((inhibit-read-only t))
    (erase-buffer)
    (setq ffl-tree--positions (make-hash-table :test 'equal))
    (insert (propertize (pcase ffl-tree--scope
                          ('ai "AI work · Domain definitions")
                          ('flow "AI work · Domain work by session")
                          ('diagnostics "Diagnostics  /  Tool activity")
                          (_ "Romacs  /  Full runtime")) 'face 'bold)
            "    " ffl-tree--stamp "\n"
            (pcase ffl-tree--scope
              ('full "")
              ('diagnostics
               (format "History / %d direct / %d wrapper candidates    Counts may overlap live activity\n"
                       (plist-get ffw--summary :direct) (plist-get ffw--summary :candidates)))
              (_ (if (zerop (plist-get ffw--summary :artifacts))
                     "No domain definitions yet. Use define-skill-function or define-skill-macro in a project session.\n"
                   "")))
            (if (eq ffl-tree--scope 'full) ""
              (concat (propertize (format "project: %s" (if ffl-tree--project
                                                            (ffw--project-label ffl-tree--project)
                                                          "all")) 'face 'bold)
                      "    P focus here   [/] choose project   u show all\n"))
            "TAB toggle   n/p move   a expand   0 fold   g refresh   q quit\n"
            (pcase ffl-tree--scope
              ('full "All projects   f AI view   1-7/o jump   i inspect task   l load logical-reasoning")
              ('flow "x domain definitions   d diagnostics   f full runtime")
              ('diagnostics "d domain definitions   x domain sessions   f full runtime")
              (_ "x domain sessions   d diagnostics   f full runtime   i inspect task   1-7 jump"))
            "\n\n")
    (dolist (root ffl-tree--roots) (ffl-tree--render root nil))
    (ffl-tree--goto path)
    (set-buffer-modified-p nil)))

(defun fatfingererr/runtime-tree-refresh (&optional initial)
  "Snapshot registries and refresh visible rows without running checks."
  (interactive)
  (let ((path (ffl-tree--path)))
    (pcase ffl-tree--scope
      ('full (setq ffl-tree--roots (ffl-tree--snapshot)
              ffl-tree--stamp (format "%s    Tasks %d    Skills %d"
                                      (format-time-string "%H:%M:%S")
                                      (hash-table-count ffl--worlds) (hash-table-count ffl--skills))))
      ('diagnostics
       (setq ffl-tree--roots (ffw--diagnostics)
            ffl-tree--stamp (format "Live / %d evals / %d bindings and registrations / %d cross-session fetches"
                                    (plist-get ffw--summary :live)
                                    (plist-get ffw--summary :definitions)
                                    (plist-get ffw--summary :reuse))))
      (_ (setq ffl-tree--roots (ffw--business-tree (eq ffl-tree--scope 'flow))
               ffl-tree--stamp (format "%d domain items · %d contributing · %d reviewed sessions"
                                       (plist-get ffw--summary :artifacts)
                                       (plist-get ffw--summary :sessions)
                                       (plist-get ffw--summary :reviewed)))))
    (when (and initial (eq ffl-tree--scope 'ai)) (ffw--open-groups))
    (ffl-tree--draw path)))

(defun fatfingererr/runtime-tree-toggle ()
  "Expand or collapse the current branch."
  (interactive)
  (let ((path (ffl-tree--path)))
    (when (get-text-property (line-beginning-position) 'ffl-branch)
      (if (gethash path ffl-tree--open)
          (remhash path ffl-tree--open)
        (puthash path t ffl-tree--open))
      (ffl-tree--draw path))))

(defun fatfingererr/runtime-tree-fold ()
  "Collapse every branch."
  (interactive)
  (clrhash ffl-tree--open)
  (ffl-tree--draw (ffl-tree--path)))

(defun fatfingererr/runtime-tree-expand ()
  "Expand the seven logical chapters. Leave the namespace index on demand."
  (interactive)
  (cl-labels ((expand (node parent)
                (let ((path (cons (car node) parent)) (kids (nth 2 node)))
                  (when (and kids (not (functionp kids))
                             (not (eq (car-safe (car parent)) 'syntax)))
                    (puthash path t ffl-tree--open)
                    (dolist (child kids) (expand child path))))))
    (dolist (node ffl-tree--roots)
      (when (or (integerp (car node)) (not (eq ffl-tree--scope 'full))) (expand node nil))))
  (ffl-tree--draw (ffl-tree--path)))

(defun fatfingererr/runtime-tree-jump ()
  "Open the chapter matching the pressed digit, or Others with o."
  (interactive)
  (let ((path (list (if (eq last-command-event ?o) 'others (- last-command-event ?0)))))
    (puthash path t ffl-tree--open)
    (ffl-tree--draw path)))

(defun fatfingererr/runtime-tree-right ()
  "Open a branch or move to its first child."
  (interactive)
  (when (get-text-property (line-beginning-position) 'ffl-branch)
    (if (gethash (ffl-tree--path) ffl-tree--open)
        (forward-line 1)
      (fatfingererr/runtime-tree-toggle))))

(defun fatfingererr/runtime-tree-left ()
  "Fold an open branch or move to its parent."
  (interactive)
  (let ((path (ffl-tree--path)))
    (cond ((gethash path ffl-tree--open) (fatfingererr/runtime-tree-toggle))
          ((cdr path) (ffl-tree--goto (cdr path))))))

(defun fatfingererr/runtime-tree-inspect ()
  "Open the task inspector only for the exact displayed generation."
  (interactive)
  (let ((h (cl-loop for k in (ffl-tree--path) when (consp k)
                    thereis (cond ((eq (cadr k) 'logic) k)
                                  ((and (consp (car k)) (eq (cadar k) 'logic)) (car k))))))
    (unless h (user-error "Select a task row or one of its children"))
    (ffl--current h)
    (fatfingererr/logic-inspect (car h))))

(defun fatfingererr/runtime-tree-load-skill ()
  "Load the bundled logical-reasoning contract on explicit request."
  (interactive)
  (unless (eq ffl-tree--scope 'full) (user-error "Press f for the full registry first"))
  (let ((spec (fatfingererr/logic-skill 'logical-reasoning)))
    (puthash (list (list 'logical-reasoning (plist-get spec :version)) 'formulas 4)
             t ffl-tree--open))
  (dolist (path '((4) (formulas 4))) (puthash path t ffl-tree--open))
  (fatfingererr/runtime-tree-refresh)
  (ffl-tree--goto '(formulas 4)))

(defvar fatfingererr/runtime-tree-mode-map
  (let ((m (make-sparse-keymap)))
    (set-keymap-parent m special-mode-map)
    (dolist (key '("TAB" "RET" "<tab>" "<return>"))
      (define-key m (kbd key) #'fatfingererr/runtime-tree-toggle))
    (dolist (key '("1" "2" "3" "4" "5" "6" "7" "o"))
      (define-key m (kbd key) #'fatfingererr/runtime-tree-jump))
    (define-key m (kbd "0") #'fatfingererr/runtime-tree-fold)
    (define-key m (kbd "a") #'fatfingererr/runtime-tree-expand)
    (define-key m (kbd "<left>") #'fatfingererr/runtime-tree-left)
    (define-key m (kbd "<right>") #'fatfingererr/runtime-tree-right)
    (define-key m (kbd "n") #'forward-line)
    (define-key m (kbd "p") #'previous-line)
    (define-key m (kbd "g") #'fatfingererr/runtime-tree-refresh)
    (define-key m (kbd "i") #'fatfingererr/runtime-tree-inspect)
    (define-key m (kbd "l") #'fatfingererr/runtime-tree-load-skill)
    m))

;; Update existing tree buffers on configuration reload, too.
(define-key fatfingererr/runtime-tree-mode-map (kbd "x") #'fatfingererr/runtime-tree-flow)
(define-key fatfingererr/runtime-tree-mode-map (kbd "d") #'fatfingererr/runtime-tree-diagnostics)
(define-key fatfingererr/runtime-tree-mode-map (kbd "f") #'fatfingererr/runtime-tree-full)
(define-key fatfingererr/runtime-tree-mode-map (kbd "P") #'fatfingererr/runtime-tree-focus)
(define-key fatfingererr/runtime-tree-mode-map (kbd "/") #'fatfingererr/runtime-tree-project)
(define-key fatfingererr/runtime-tree-mode-map (kbd "u") #'fatfingererr/runtime-tree-all-projects)

(define-derived-mode fatfingererr/runtime-tree-mode special-mode "Runtime Tractatus"
  "Browse a snapshot of the editor's registered knowledge and other bindings."
  (setq-local truncate-lines t)
  (setq-local ffl-tree--open (make-hash-table :test 'equal))
  (puthash '(1) t ffl-tree--open))

(defconst ffl-tree--buffer-name "*Romacs Runtime Tractatus*")

(defun ffl-tree--buffer ()
  "Find the inspector, migrating the original buffer without resetting its state."
  (let ((b (get-buffer ffl-tree--buffer-name))
        (old (get-buffer "*Romacs Runtime Tree*")))
    (when (and b (not (eq (buffer-local-value 'major-mode b) 'fatfingererr/runtime-tree-mode)))
      (user-error "Runtime Tractatus buffer name already in use"))
    (when (and (not b) old
               (eq (buffer-local-value 'major-mode old) 'fatfingererr/runtime-tree-mode))
      (with-current-buffer old
        (rename-buffer ffl-tree--buffer-name)
        (setq mode-name "Runtime Tractatus"))
      (setq b old))
    b))

(defun fatfingererr/runtime-tree ()
  "Browse the current Romacs runtime under seven Tractatus headings."
  (interactive)
  (let ((b (ffl-tree--buffer)))
    (pop-to-buffer (or b (get-buffer-create ffl-tree--buffer-name)))
    (unless b (fatfingererr/runtime-tree-mode))
    (if (and b (eq ffl-tree--scope 'ai)) (fatfingererr/runtime-tree-refresh)
      (ffl-tree--switch 'ai))))

(provide 'agent-runtime-tree)
;;; agent-runtime-tree.el ends here
