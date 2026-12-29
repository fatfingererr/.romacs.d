;;; agent-runtime.el --- Call registered reports without a model -*- lexical-binding: t; -*-

(require 'cl-lib)
(require 'json)
(require 'subr-x)

(defvar fatfingererr/runtime--reports (make-hash-table :test 'eq))
(defvar fatfingererr/runtime--objects (make-hash-table :test 'eq))
(defvar fatfingererr/runtime--serial 0)
(defvar fatfingererr/runtime--editor-id
  (format "%s-%s" (emacs-pid) (format-time-string "%Y%m%dT%H%M%S")))
(defvar fatfingererr/runtime-log
  (expand-file-name "../.ai-usage/runtime.jsonl"
                    (file-name-directory (or load-file-name buffer-file-name)))
  "Metadata-only invocation log. Bind to nil to disable logging.")
(defvar fatfingererr/runtime-session nil
  "Bind to a known calling session ID, or nil when unknown.")
(defvar fatfingererr/ai-usage-run-id)
(declare-function fatfingererr/ai-usage-summary "ai-usage" (run-id))
(declare-function fatfingererr/ai-usage--append-prefix "ai-usage" (path))

(defun fatfingererr/runtime-publish (name version value validate &optional previous)
  "Validate VALUE, then publish one read-only shared object per NAME.
VERSION identifies the source snapshot. Keep short handles local and use
a project-specific NAME. Never infer ownership from a short name alone.
To replace a publication, supply its PREVIOUS handle. A failed validation
or a stale writer leaves the last publication intact. Keep VALUE immutable."
  (unless (and (symbolp name) name (or (integerp version) (stringp version))
               (functionp validate) (funcall validate value))
    (user-error "Invalid publication for %s" name))
  (unless (equal previous (car (gethash name fatfingererr/runtime--objects)))
    (user-error "Stale writer for %s" name))
  (let ((handle (list name fatfingererr/runtime--editor-id
                      (cl-incf fatfingererr/runtime--serial))))
    (puthash name (list handle version value) fatfingererr/runtime--objects)
    (copy-sequence handle)))

(defun fatfingererr/runtime-fetch (handle version)
  "Return the shared read-only object for HANDLE and current source VERSION.
Callers must obtain VERSION from the current source, e.g. a buffer's tick."
  (let ((entry (gethash (car-safe handle) fatfingererr/runtime--objects)))
    (unless (and entry (equal (car entry) handle) (equal (nth 1 entry) version))
      (user-error "Missing or stale runtime object %s" (car-safe handle)))
    (nth 2 entry)))

(defun fatfingererr/runtime-release (handle)
  "Forget a publication only if HANDLE is still current."
  (let ((name (car-safe handle)))
    (when (and name (equal handle (car (gethash name fatfingererr/runtime--objects))))
      (remhash name fatfingererr/runtime--objects)
      t)))

(defun fatfingererr/runtime-register (name description function &optional built-by)
  "Register a trusted read-only FUNCTION with a short argument DESCRIPTION.
BUILT-BY optionally identifies the session that created this report.
Only metadata is retained. FUNCTION should validate its input and data version."
  (unless (and name (symbolp name) (stringp description) (functionp function)
               (or (null built-by) (stringp built-by)))
    (user-error "Invalid local report"))
  (puthash name (list description function built-by) fatfingererr/runtime--reports)
  name)

(defun fatfingererr/runtime-index ()
  "List registered reports and their input contracts, without any data."
  (interactive)
  (let (items)
    (maphash (lambda (key spec) (push (list key (car spec)) items))
             fatfingererr/runtime--reports)
    (setq items (sort items (lambda (a b) (string< (symbol-name (car a))
                                                  (symbol-name (car b))))))
    (when (called-interactively-p 'interactive) (message "%S" items))
    items))

(defun fatfingererr/runtime--select ()
  (let* ((names (mapcar (lambda (x) (symbol-name (car x)))
                        (fatfingererr/runtime-index)))
         (choice (completing-read "Local report: " names nil t)))
    (or (and (member choice names) (intern-soft choice))
        (user-error "Select a registered report"))))

(defun fatfingererr/runtime--parse (string)
  "Read a JSON array as data. Never evaluate user-supplied expressions."
  (let ((args (json-parse-string string :array-type 'array)))
    (unless (vectorp args) (user-error "Expected a JSON array"))
    (append args nil)))

(defun fatfingererr/runtime--log (name source origin done count ok)
  (when fatfingererr/runtime-log
    (condition-case err
        (let ((coding-system-for-write 'utf-8-unix)
              (path (expand-file-name fatfingererr/runtime-log)))
          (make-directory (file-name-directory path) t)
          (write-region
           (concat (fatfingererr/ai-usage--append-prefix path)
                   (json-serialize
                    `((timestamp . ,(format-time-string "%FT%TZ" nil t))
                      (editor . ,fatfingererr/runtime--editor-id)
                      (session_id . ,(or fatfingererr/runtime-session :null))
                      (built_by . ,(or source :null))
                      (run_id . ,(or (bound-and-true-p fatfingererr/ai-usage-run-id) :null))
                      (name . ,(symbol-name name)) (origin . ,origin)
                      (requested . ,count) (completed . ,done)
                      (status . ,(if ok "ok" "error")))) "\n")
           nil path 'append 'silent))
      (error (message "Runtime log unavailable: %s" (error-message-string err))))))

(defun fatfingererr/runtime--execute (name rows origin)
  (let ((spec (gethash name fatfingererr/runtime--reports))
        (done 0) ok results)
    (unless spec (user-error "Unknown local report %s" name))
    (unless (and (consp rows) (cl-every #'proper-list-p rows))
      (user-error "Supply a non-empty list of argument lists"))
    (unwind-protect
        (progn
          (dolist (args rows)
            (push (apply (nth 1 spec) args) results)
            (cl-incf done))
          (setq ok t)
          (nreverse results))
      (fatfingererr/runtime--log name (nth 2 spec) origin done (length rows) ok))))

(defun fatfingererr/runtime-run (name &rest args)
  "Run a registered local report. Interactively, enter a JSON argument array."
  (interactive
   (let* ((key (fatfingererr/runtime--select))
          (doc (car (gethash key fatfingererr/runtime--reports))))
     (cons key (fatfingererr/runtime--parse
                (read-string (concat doc "  JSON: ") nil t "[]")))))
  (let* ((ui (called-interactively-p 'interactive))
         (value (car (fatfingererr/runtime--execute
                      name (list args) (if ui "interactive" "lisp")))))
    (when ui (message "%S" value))
    value))

(defun fatfingererr/runtime-batch (name rows)
  "Run NAME on ROWS. Interactively, select a JSON array of argument arrays."
  (interactive
   (progn
     (unless (use-region-p) (user-error "Select a JSON array of rows first"))
     (let ((rows (fatfingererr/runtime--parse
                  (buffer-substring-no-properties (region-beginning) (region-end)))))
       (unless (cl-every #'vectorp rows) (user-error "Each row must be an array"))
       (list (fatfingererr/runtime--select)
             (mapcar (lambda (row) (append row nil)) rows)))))
  (let* ((ui (called-interactively-p 'interactive))
         (values (fatfingererr/runtime--execute
                  name rows (if ui "interactive-batch" "lisp-batch"))))
    (when ui
      (with-output-to-temp-buffer "*Local report results*"
        (dolist (value values) (prin1 value) (terpri))))
    values))

(defun fatfingererr/runtime-stats ()
  "Return (NAME BATCHES COMPLETED FAILURES) rows from local metadata."
  (interactive)
  (let ((stats (make-hash-table :test 'equal)) result)
    (when (and fatfingererr/runtime-log (file-readable-p fatfingererr/runtime-log))
      (with-temp-buffer
        (insert-file-contents fatfingererr/runtime-log)
        (goto-char (point-min))
        (while (not (eobp))
          (let* ((r (ignore-errors (json-parse-string
                                    (buffer-substring (point) (line-end-position)))))
                 (key (and (hash-table-p r) (gethash "name" r))))
            (when (and (stringp key) (natnump (gethash "completed" r)))
              (let ((row (or (gethash key stats) (list key 0 0 0))))
                (cl-incf (nth 1 row))
                (cl-incf (nth 2 row) (gethash "completed" r))
                (unless (equal (gethash "status" r) "ok") (cl-incf (nth 3 row)))
                (puthash key row stats))))
          (forward-line))))
    (maphash (lambda (_ row) (push row result)) stats)
    (when (called-interactively-p 'interactive)
      (message "Report / calls / completed / errors: %S" result))
    result))

(fatfingererr/runtime-register 'usage "Token usage for one labeled run [run-id]"
                               #'fatfingererr/ai-usage-summary)
(fatfingererr/runtime-register 'reuse "Local invocation totals []"
                               #'fatfingererr/runtime-stats)

(provide 'agent-runtime)
;;; agent-runtime.el ends here
