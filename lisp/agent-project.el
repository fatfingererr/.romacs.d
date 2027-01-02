;;; agent-project.el --- Project reports and explicit verification commands -*- lexical-binding: t; -*-

(require 'agent-runtime-work)

(defvar ffp--cache (make-hash-table :test 'equal)
  "Owned handles and small status fields. The runtime owns the data.")

(defun ffp--root (dir)
  (let ((root (ffw--outside (or dir (plist-get ffw--actor :project) default-directory))))
    (unless (and root (file-directory-p root)) (user-error "Choose an external local project"))
    root))

(defun ffp--git (dir &rest args)
  "Run Git directly in DIR without optional locks or an external file monitor."
  (let ((default-directory dir)
        (process-environment (copy-sequence process-environment)))
    (dolist (key '("GIT_DIR" "GIT_WORK_TREE" "GIT_INDEX_FILE" "GIT_COMMON_DIR"))
      (setenv key nil))
    (with-temp-buffer
      (let ((status (apply #'process-file "git" nil t nil
                           "--no-optional-locks" "-c" "core.fsmonitor=false" args)))
        (ffw--observe (if (equal (car args) "status") 'git-status 'git-identity)
                      (if (integerp status) status 'interrupted))
        (unless (equal status 0) (user-error "Git query failed, status %s" status))
        (buffer-string)))))

(defun ffp--git-summary (raw)
  "Read porcelain v2 NUL records. Do not return filenames."
  (let ((lines (split-string raw "\0" t))
        (index 0) (work 0) (new 0) (conflict 0) head branch)
    (while lines
      (let ((s (pop lines)))
        (cond
         ((string-prefix-p "# branch.oid " s) (setq head (substring s 13)))
         ((string-prefix-p "# branch.head " s) (setq branch (substring s 14)))
         ((string-prefix-p "? " s) (cl-incf new))
         ((string-prefix-p "u " s) (cl-incf conflict))
         ((memq (aref s 0) '(?1 ?2))
          (unless (= (aref s 2) ?.) (cl-incf index))
          (unless (= (aref s 3) ?.) (cl-incf work))
          (when (= (aref s 0) ?2) (pop lines))))))
    (unless (and head branch) (user-error "Incomplete Git status"))
    (list :head head :branch branch :staged index :unstaged work
          :untracked-entries new :conflicts conflict)))

(defun ffp--git-probe (root)
  (let* ((identity (ffp--git root "rev-parse" "--show-toplevel" "--absolute-git-dir"))
         (top (car (split-string identity "[\r\n]+" t)))
         (raw (ffp--git root "status" "--porcelain=v2" "--branch" "-z" "--untracked-files=normal")))
    (unless (and top (file-equal-p top root)) (user-error "Select the Git worktree root"))
    (list (secure-hash 'sha256 (concat "git-v1\0" root "\0" identity "\0" raw)) raw)))

(defconst ffp--skip '("node_modules" "target" "build" "dist" "__pycache__" "vendor"))

(defun ffp--files-probe (root)
  "Fingerprint visible file metadata and visiting buffer identities and ticks."
  (let ((dirs (list root)) (n 0) rows)
    (while dirs
      (let ((dir (pop dirs)))
        (dolist (path (directory-files dir t "\\`[^.]" nil))
          (when (> (cl-incf n) 2000) (user-error "Index limit reached. Select a smaller root"))
          (unless (or (file-symlink-p path) (member (file-name-nondirectory path) ffp--skip))
            (let* ((a (file-attributes path)) (ty (and a (file-attribute-type a))))
              (unless a (user-error "Source changed during index scan"))
              (cond
               ((eq ty t) (push path dirs))
               ((null ty)
                (let ((b (get-file-buffer path)))
                  (push (list (substring path (length root))
                              (file-attribute-size a)
                              (file-attribute-modification-time a)
                              (file-attribute-status-change-time a)
                              (file-attribute-file-identifier a)
                              (and b (with-current-buffer b
                                       (list (buffer-name b) (buffer-chars-modified-tick)
                                             (buffer-modified-p)))))
                        rows)))))))))
    (let ((print-length nil) (print-level nil) (print-circle nil))
      (list (secure-hash 'sha256 (prin1-to-string (list 'files-v1 root ffp--skip rows))) rows))))

(defun ffp--query (kind dir expected select)
  "Verify KIND under DIR, then apply SELECT to the current publication.
EXPECTED pins a prior handle. Retain stage timings for the runtime tree."
  (let* ((root (ffp--root dir)) (key (list kind root))
         (prior (gethash key ffp--cache)) (old (plist-get prior :handle))
         (active (car (gethash (car-safe old) my/runtime--objects)))
         (valid (and old (equal active old)))
         (start (float-time))
         (probe (if (eq kind 'files) (ffp--files-probe root) (ffp--git-probe root)))
         (verified (float-time))
         (rev (car probe)) (same (and valid (equal rev (plist-get prior :revision))))
         (reason (cond (same 'same-revision)
                       ((not old) 'first-query)
                       ((not valid) 'released)
                       (t 'source-changed)))
         (handle old) value)
    (when (and expected (not (and same (equal expected old))))
      (ffw--observe 'snapshot 'rejected)
      (user-error "Expired or mismatched project snapshot"))
    (if same
        (setq value (my/runtime-fetch old rev))
      (setq value (if (eq kind 'files)
                      (sort (mapcar #'car (cadr probe)) #'string<)
                    (ffp--git-summary (cadr probe))))
      (let ((name (intern (format "project-%s-%s" kind (secure-hash 'sha256 root)))))
        (setq handle (my/runtime-publish name rev value #'listp (and valid old)))))
    (let* ((ready (float-time))
           (result (ffl--copy (funcall select value)))
           (finished (float-time))
           (meta (list :handle (ffl--copy handle) :revision rev
                       :hits (if same (1+ (plist-get prior :hits)) 0)
                       :size (if (eq kind 'files) (length value) 1))))
      (puthash key
               (append meta
                       (list :reason reason :verify-ms (* 1000 (- verified start))
                             :build-ms (if same 0.0 (* 1000 (- ready verified)))
                             :select-ms (* 1000 (- finished ready))))
               ffp--cache)
      (ffw--observe 'snapshot (if same 'hit 'built))
      (append (ffl--copy meta) (list :cache (if same 'hit 'built) :result result)))))

(defun my/project-git (&optional root expected)
  "Summarize current worktree ROOT. EXPECTED pins a previous handle."
  (ffp--query 'git root expected #'identity))

(defun my/file-select (&optional contains limit)
  "Prepare a path selector for literal CONTAINS and LIMIT.
A nil CONTAINS matches every indexed name. LIMIT defaults to ten.
Applying the selector returns the match count and up to LIMIT paths."
  (let ((limit (or limit 10)))
    (unless (and (or (null contains) (stringp contains))
                 (integerp limit) (<= 0 limit 50))
      (user-error "Use a literal string and a limit from 0 to 50"))
    (lambda (names)
      (let ((matches (if contains
                         (seq-filter (lambda (name) (string-search contains name)) names)
                       names)))
        (list :matches (length matches) :paths (seq-take matches limit))))))

(defun my/project-files (&optional root contains limit expected)
  "Select up to LIMIT indexed names containing literal CONTAINS under ROOT.
EXPECTED, when non-nil, pins a previous handle after checking current sources."
  (ffp--query 'files root expected (my/file-select contains limit)))

(defun my/project-pick (root selections &optional expected)
  "Run SELECTIONS against one newly checked file snapshot under ROOT.
SELECTIONS is a nonempty list or vector of lists or arrays, each containing
optional CONTAINS and LIMIT as in `my/project-files'. JSON null selects the
default. Return a single handle with one :result entry per selection in order.
EXPECTED, when non-nil, pins a previous handle. Calls always check the source."
  (unless (and (or (proper-list-p selections) (vectorp selections))
               (> (length selections) 0))
    (user-error "Supply a nonempty list or array of file selections"))
  (let ((selectors
         (mapcar (lambda (row)
                   (unless (and (or (proper-list-p row) (vectorp row))
                                (<= (length row) 2))
                     (user-error "Selections take at most a literal string and a limit"))
                   (apply #'my/file-select
                          (mapcar (lambda (arg) (unless (eq arg :null) arg)) row)))
                 selections)))
    (ffp--query 'files root expected
                (lambda (names)
                  (mapcar (lambda (select) (funcall select names)) selectors)))))

(defun my/project-release (handle)
  "Release only the project snapshot identified by the full HANDLE."
  (let ((key (cl-find-if (lambda (k) (equal handle (plist-get (gethash k ffp--cache) :handle)))
                         (hash-table-keys ffp--cache))))
    (unless key (user-error "Unknown project handle"))
    (my/runtime-release handle)
    (remhash key ffp--cache)))

(defun my/project-measure (report root &optional cold-ids repeat-ids)
  "Run REPORT twice on ROOT and verify identical revisions and answers.
Optional COLD-IDS and REPEAT-IDS are distinct, previously recorded usage
labels, one per participating session including setup and retries.
No provider request is made here. Keep one row per label."
  (unless (memq report '(project-git project-files)) (user-error "Unknown project report"))
  (let ((ids (append cold-ids repeat-ids))
        (args (if (eq report 'project-files) (list root nil 0) (list root)))
        (print-length nil) (print-level nil) (print-circle nil))
    (unless (and (eq (null cold-ids) (null repeat-ids))
                 (cl-every (lambda (x) (and (stringp x) (not (string-empty-p x)))) ids)
                 (= (length ids) (length (delete-dups (copy-sequence ids)))))
      (user-error "Supply both sets of distinct usage labels or neither"))
    (cl-labels
        ((sample (params)
           (let* ((start (float-time))
                  (r (apply #'my/runtime-run report params))
                  (ms (* 1000 (- (float-time) start))))
             (cons r (list :cache (plist-get r :cache) :ms ms
                           :bytes (string-bytes (prin1-to-string r))))))
         (usage (labels)
           (if labels
               (mapcar (lambda (id) (cons id (my/ai-usage-summary id))) labels)
             :unknown)))
      (let* ((a (sample args)) (h (plist-get (car a) :handle))
             (b (sample (append args (list h)))))
        (unless (and (eq 'hit (plist-get (car b) :cache))
                     (cl-every (lambda (k) (equal (plist-get (car a) k) (plist-get (car b) k)))
                               '(:result :revision :handle :size)))
          (user-error "Inconsistent project report"))
        (list :report report :size (plist-get (car a) :size) :same t
              :first (cdr a) :repeat (cdr b)
              :cold-usage (usage cold-ids) :repeat-usage (usage repeat-ids))))))

(my/runtime-register 'project-git "Worktree status [root, expected]" #'my/project-git)
(my/runtime-register 'project-files "File index [root, contains, limit, expected]" #'my/project-files)
(my/runtime-register 'project-pick "File selections [root, [[contains, limit]...], expected]" #'my/project-pick)

(defun my/project-init (root)
  "Create ROOT/.romacs/ only after verifying its local Git exclusion.
ROOT must be an authorized local Git worktree root.  Never untrack files,
edit shared ignore rules or evaluate project code.  Return paths and status."
  (interactive "DGit worktree root: ")
  (unless (and (stringp root) (file-name-absolute-p root))
    (user-error "Supply an explicit absolute worktree root"))
  (let* ((dir (ffp--root root))
         (top (string-trim-right (ffp--git dir "rev-parse" "--show-toplevel")))
         (local (expand-file-name ".romacs" dir))
         (rule "/.romacs/")
         (exclude (expand-file-name
                   (string-trim-right (ffp--git dir "rev-parse" "--git-path" "info/exclude"))
                   dir))
         (info (file-name-directory exclude))
         (live (find-buffer-visiting exclude))
         added)
    (unless (file-equal-p dir top) (user-error "Select the Git worktree root"))
    (when (or (file-symlink-p local)
              (and (file-exists-p local) (not (file-directory-p local)))
              (file-symlink-p (directory-file-name info)) (file-symlink-p exclude)
              (and (file-exists-p exclude) (not (file-regular-p exclude))))
      (user-error "Expected ordinary .romacs directory and Git exclude file"))
    (unless (string-empty-p (ffp--git dir "ls-files" "-z" "--" ".romacs"))
      (user-error "Already tracked under .romacs, resolve the index explicitly"))
    (when (and live (buffer-modified-p live))
      (user-error "Save or reconcile the visiting Git exclude buffer first"))
    (with-temp-buffer
      (set-buffer-multibyte nil)
      (when (file-exists-p exclude) (insert-file-contents-literally exclude))
      (goto-char (point-min))
      (let ((case-fold-search nil))
        (unless (re-search-forward (concat "^" (regexp-quote rule) "\r?$") nil t)
          (make-directory info t)
          (let ((coding-system-for-write 'no-conversion))
            (write-region (concat (unless (or (= (buffer-size) 0) (eq (char-before (point-max)) ?\n))
                                    "\n")
                                  rule "\n") nil exclude 'append 'silent))
          (setq added t))))
    ;; A trailing slash alone can match even when !.romacs/ re-includes files.
    (let ((probe ".romacs/.romacs-ignore-probe"))
      (unless (equal probe (condition-case nil
                               (string-trim-right (ffp--git dir "check-ignore" "--" probe))
                             (user-error nil)))
        (user-error "Git did not confirm .romacs/ exclusion. Check overriding ignore rules")))
    (make-directory local t)
    (let ((result (list :directory (file-name-as-directory local)
                        :exclude exclude :added added :ignored t)))
      (when (called-interactively-p 'interactive) (message "%S" result))
      result)))

(defun my/project-read (root name reader)
  "Call READER at the start of ROOT-relative NAME with source metadata.
Use a complete visiting buffer, including unsaved edits, or read from disk.
READER takes no arguments.  Return :value, :source, :modified and :sha256."
  (let* ((dir (ffp--root root))
         (file (expand-file-name name dir)))
    (unless (and (not (file-name-absolute-p name)) (not (file-remote-p file))
                 (file-in-directory-p (file-truename file) dir))
      (user-error "Expected a relative project input"))
    (let ((live (or (get-file-buffer file) (find-buffer-visiting file))))
      (with-temp-buffer
        (unless live (insert-file-contents file))
        (with-current-buffer (or live (current-buffer))
          (when (buffer-narrowed-p) (user-error "Partial input: %s" name))
          (save-match-data
            (save-excursion
              (goto-char (point-min))
              (let ((buffer-read-only t))
                (list :source (if live 'buffer 'disk)
                      :modified (and live (buffer-modified-p))
                      :sha256 (secure-hash 'sha256 (current-buffer))
                      :value (funcall reader))))))))))

(defun my/project-check (root program args &optional subdir)
  "Run authorized PROGRAM with separate string ARGS on saved files in ROOT.
Optional SUBDIR selects a working directory within ROOT.  Report unsaved
paths and the last 800 characters of combined output.  May write artifacts."
  (let* ((dir (ffp--root root))
         (default-directory (if subdir (ffp--root (expand-file-name subdir dir)) dir))
         (coding-system-for-read 'utf-8))
    (unless (or (file-equal-p default-directory dir)
                (file-in-directory-p default-directory dir))
      (user-error "Check directory outside project"))
    (unless (and (stringp program) (proper-list-p args) (seq-every-p #'stringp args))
      (user-error "Pass a program and a list of string arguments"))
    (unless (executable-find program) (user-error "Missing executable: %s" program))
    (let ((unsaved (delq nil (mapcar
                              (lambda (b)
                                (let ((file (buffer-file-name b)))
                                  (when (and file (buffer-modified-p b)
                                             (not (file-remote-p file))
                                             (file-in-directory-p file dir))
                                    (file-relative-name file dir))))
                              (buffer-list)))))
      (with-temp-buffer
        (let ((status (apply #'process-file program nil '(t t) nil args)))
          (list :source 'disk :unsaved unsaved :status status
                :summary (string-trim (buffer-substring-no-properties
                                       (max (point-min) (- (point-max) 800)) (point-max)))))))))

(provide 'agent-project)
;;; agent-project.el ends here
