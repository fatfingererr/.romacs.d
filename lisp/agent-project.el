;;; agent-project.el --- Versioned read-only project reports -*- lexical-binding: t; -*-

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
  "Check the current source even when the caller supplied an old handle."
  (let* ((root (ffp--root dir)) (key (list kind root))
         (prior (gethash key ffp--cache)) (old (plist-get prior :handle))
         (active (car (gethash (car-safe old) fatfingererr/runtime--objects)))
         (valid (and old (equal active old)))
         (probe (if (eq kind 'files) (ffp--files-probe root) (ffp--git-probe root)))
         (rev (car probe)) (same (and valid (equal rev (plist-get prior :revision))))
         (handle old) value)
    (when (and expected (not (and same (equal expected old))))
      (ffw--observe 'snapshot 'rejected)
      (user-error "Expired or mismatched project snapshot"))
    (if same
        (setq value (fatfingererr/runtime-fetch old rev))
      (setq value (if (eq kind 'files)
                      (sort (mapcar #'car (cadr probe)) #'string<)
                    (ffp--git-summary (cadr probe))))
      (let ((name (intern (format "project-%s-%s" kind (secure-hash 'sha256 root)))))
        (setq handle (fatfingererr/runtime-publish name rev value #'listp (and valid old)))))
    (let* ((result (funcall select value))
           (meta (list :handle (ffl--copy handle) :revision rev
                       :hits (if same (1+ (plist-get prior :hits)) 0)
                       :size (if (eq kind 'files) (length value) 1))))
      (puthash key meta ffp--cache)
      (ffw--observe 'snapshot (if same 'hit 'built))
      (append (ffl--copy meta) (list :cache (if same 'hit 'built) :result (ffl--copy result))))))

(defun fatfingererr/project-git (&optional root expected)
  "Summarize current worktree ROOT. EXPECTED pins a previous handle."
  (ffp--query 'git root expected #'identity))

(defun fatfingererr/project-files (&optional root contains limit expected)
  "Select up to LIMIT indexed names containing literal CONTAINS under ROOT."
  (unless (and (or (null contains) (stringp contains))
               (integerp (or limit 10)) (<= 0 (or limit 10) 50))
    (user-error "Use a literal string and a limit from 0 to 50"))
  (ffp--query 'files root expected
              (lambda (names)
                (let ((matches (if contains
                                   (seq-filter (lambda (s) (string-search contains s)) names)
                                 names)))
                  (list :matches (length matches) :paths (seq-take matches (or limit 10)))))))

(defun fatfingererr/project-release (handle)
  "Release only the project snapshot identified by the full HANDLE."
  (let ((key (cl-find-if (lambda (k) (equal handle (plist-get (gethash k ffp--cache) :handle)))
                         (hash-table-keys ffp--cache))))
    (unless key (user-error "Unknown project handle"))
    (fatfingererr/runtime-release handle)
    (remhash key ffp--cache)))

(defun fatfingererr/project-measure (report root &optional cold-ids repeat-ids)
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
                  (r (apply #'fatfingererr/runtime-run report params))
                  (ms (* 1000 (- (float-time) start))))
             (cons r (list :cache (plist-get r :cache) :ms ms
                           :bytes (string-bytes (prin1-to-string r))))))
         (usage (labels)
           (if labels
               (mapcar (lambda (id) (cons id (fatfingererr/ai-usage-summary id))) labels)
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

(fatfingererr/runtime-register 'project-git "Worktree status [root, expected]" #'fatfingererr/project-git)
(fatfingererr/runtime-register 'project-files "File index [root, contains, limit, expected]" #'fatfingererr/project-files)

(provide 'agent-project)
;;; agent-project.el ends here
