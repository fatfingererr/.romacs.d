;;; jump.el --- Source navigation  -*- lexical-binding: t; -*-

(require 'seq)

(defun my/rebuild-tags ()
  "Recursively index source files in the Romacs repository with etags.
Include tracked and unignored new files, and write TAGS at the root."
  (interactive)
  (let* ((default-directory my/config-directory)
         (etags (or (executable-find "etags")
                    (user-error "Cannot find etags on exec-path")))
         (files
          (with-temp-buffer
            (unless (eq 0 (call-process "git" nil t nil "ls-files" "-z"
                                        "--cached" "--others" "--exclude-standard"
                                        "--" "*.el" "*.c" "*.h" "*.cc" "*.cpp"
                                        "*.cxx" "*.hh" "*.hpp" "*.hxx" "*.py" "*.rs"))
              (user-error "Cannot list Romacs source files: %s" (buffer-string)))
            (seq-filter
             (lambda (file)
               (and (file-regular-p file) (not (file-symlink-p file))))
             (split-string (buffer-string) "\0" t))))
         (tags (expand-file-name "TAGS")))
    (unless files
      (user-error "No supported source files in %s" default-directory))
    (let ((output (make-temp-file (expand-file-name ".TAGS-"))))
      (unwind-protect
          (with-temp-buffer
            (insert (mapconcat (lambda (file) (concat "./" file)) files "\n") "\n")
            (let ((coding-system-for-write 'utf-8-unix))
              (unless (eq 0 (call-process-region (point-min) (point-max)
                                                etags t t nil "-o" output "-"))
                (user-error "etags failed: %s" (buffer-string))))
            (rename-file output tags t))
        (when (file-exists-p output)
          (delete-file output))))
    (message "Indexed %d files in %s" (length files) tags)
    tags))

;; For C++ sources that define members as `Class::name(...)'.

(defun my/goto-define ()
  "On a `Class::name(' line, jump to the first place NAME occurs in the buffer."
  (interactive)
  (beginning-of-line)
  (search-forward "::")
  (let ((name (buffer-substring-no-properties (point) (1- (search-forward "(")))))
    (goto-char (point-min))
    (search-forward name)
    (recenter-top-bottom)))

(defun my/goto-fn-line ()
  "Jump back to the previous `::' line, the definition point is in."
  (interactive)
  (search-backward "::"))

(defun my/quick-goto-define ()
  "From inside a definition, jump to where its name is first used."
  (interactive)
  (my/goto-fn-line)
  (my/goto-define))

(defun my/goto-function ()
  "On a declaration `TYPE name(', jump to its last `::name' definition."
  (interactive)
  (back-to-indentation)
  (search-forward " ")
  (let ((name (buffer-substring-no-properties (point) (1- (search-forward "(")))))
    (goto-char (point-max))
    (search-backward (concat "::" name))
    (recenter-top-bottom)))


(require 'subr-x)

(defvar my/tags-pending (make-hash-table :test #'equal))

(defun my/tags-git (root &rest args)
  "Run Git with ARGS in ROOT and return its stdout on success."
  (let ((default-directory root)
        (coding-system-for-read 'utf-8-unix))
    (with-temp-buffer
      (when (eq 0 (apply #'process-file "git" nil '(t nil) nil args))
        (buffer-string)))))

(defun my/tags-cache (root)
  "Return the cache directory for Git worktree ROOT."
  (expand-file-name (secure-hash 'sha256 root)
                    (expand-file-name "cache/etags/" my/config-directory)))

(defun my/tags-exclude (root path rule)
  "Ensure Git worktree ROOT ignores PATH via local exclude RULE."
  (unless (my/tags-git root "check-ignore" "--" path)
    (let* ((result (my/tags-git root "rev-parse" "--git-path" "info/exclude"))
           (file (and result (expand-file-name (string-trim result) root))))
      (unless file (error "Cannot locate Git exclude in %s" root))
      (make-directory (file-name-directory file) t)
      (with-temp-buffer
        (when (file-exists-p file) (insert-file-contents file))
        (unless (save-excursion
                  (goto-char (point-min))
                  (re-search-forward (concat "^" (regexp-quote rule) "$") nil t))
          (goto-char (point-max))
          (unless (bolp) (insert "\n"))
          (insert rule "\n")
          (write-region (point-min) (point-max) file nil 'silent)))
      (unless (my/tags-git root "check-ignore" "--" path)
        (error "Git exclude does not cover %s in %s" path root)))))

(defun my/tags-build (root cache head)
  "Build TAGS from ROOT and publish it in CACHE for commit HEAD."
  (let* ((default-directory root)
         (etags (or (executable-find "etags") (error "Cannot find etags")))
         (raw (my/tags-git root "ls-files" "-z" "--cached" "--others"
                           "--exclude-standard" "--"
                           "*.el" "*.c" "*.h" "*.cc" "*.cpp" "*.cxx" "*.hh"
                           "*.hpp" "*.hxx" "*.py" "*.rs" "*.js" "*.ts"
                           "*.java" "*.go" "*.rb" "*.php" "*.sh"))
         (output (make-temp-file (expand-file-name ".TAGS-" cache)))
         (stamp (expand-file-name "HEAD" cache)))
    (unwind-protect
        (progn
          (unless raw (error "Cannot list source files in %s" root))
          (with-temp-buffer
            (dolist (file (delete-dups (split-string raw "\0" t)))
              (when (and (file-regular-p file) (not (file-symlink-p file)))
                (when (string-match-p "[\n\r]" file)
                  (error "etags cannot read this filename from stdin: %S" file))
                (insert (expand-file-name file root) "\n")))
            (unless (zerop (buffer-size))
              (let ((coding-system-for-write 'utf-8-unix))
                (unless (eq 0 (call-process-region
                               (point-min) (point-max) etags t t nil
                               "-o" output "-"))
                  (error "etags failed in %s: %s" root (buffer-string))))))
          (when (equal head (my/tags-git root "rev-parse" "--verify" "HEAD"))
            (when (file-exists-p stamp) (delete-file stamp))
            (rename-file output (expand-file-name "TAGS" cache) t)
            (write-region head nil stamp nil 'silent)))
      (when (file-exists-p output) (delete-file output)))))

(defun my/tags-refresh (root)
  "Ensure ROOT has a local Projectile marker and refresh its cached TAGS."
  (unwind-protect
      (let* ((head (my/tags-git root "rev-parse" "--verify" "HEAD"))
             (cache (my/tags-cache root))
             (stamp (expand-file-name "HEAD" cache))
             (marker (expand-file-name ".projectile" root)))
        (unless (or (file-exists-p marker) (file-symlink-p marker)
                    (my/tags-git root "ls-files" "--error-unmatch" "--" ".projectile"))
          (my/tags-exclude root ".projectile" "/.projectile")
          (write-region "" nil marker nil 'silent nil 'excl))
        (when (and head
                   (not (and (file-exists-p (expand-file-name "TAGS" cache))
                             (file-readable-p stamp)
                             (with-temp-buffer
                               (insert-file-contents-literally stamp)
                               (equal head (buffer-string))))))
          (my/tags-exclude my/config-directory
                           (file-relative-name (expand-file-name "TAGS" cache)
                                               my/config-directory)
                           "/cache/etags/")
          (make-directory cache t)
          (my/tags-build root cache head)))
    (remhash root my/tags-pending)))

(defun my/tags-queue (dir)
  "Queue a Git TAGS check for the local worktree containing DIR."
  (when (and (stringp dir) (not (file-remote-p dir)))
    (when-let* ((top (locate-dominating-file dir ".git"))
                (root (file-name-as-directory (file-truename top))))
      (unless (gethash root my/tags-pending)
        (puthash root
                 (run-with-idle-timer
                  0.2 nil
                  (lambda (worktree)
                    (condition-case err
                        (my/tags-refresh worktree)
                      (error (message "Project TAGS: %s" (error-message-string err)))))
                  root)
                 my/tags-pending))
      root)))

(defun my/tags-attach ()
  "Queue a Git TAGS check and select the worktree table in this buffer."
  (when-let* ((root (my/tags-queue default-directory)))
    (setq-local tags-table-list
                (cons (expand-file-name "TAGS" (my/tags-cache root))
                      (remove (expand-file-name "TAGS" (my/tags-cache root))
                              tags-table-list)))))

(defun my/tags-agent (cwd &rest _)
  "Queue a Git TAGS check when starting an agent in CWD."
  (my/tags-queue cwd))

(defun my/tags-projectile ()
  "Queue a Git TAGS check after Projectile switches projects."
  (my/tags-queue (projectile-project-root)))

(require 'etags)
(add-to-list 'revert-without-query
             (concat "\\\`" (regexp-quote
                           (file-name-as-directory
                            (expand-file-name "cache/etags" my/config-directory)))
                     "[[:xdigit:]]+/TAGS\\'"))
(add-hook 'find-file-hook #'my/tags-attach)
(add-hook 'dired-after-readin-hook #'my/tags-attach)
(with-eval-after-load 'projectile
  (add-hook 'projectile-after-switch-project-hook #'my/tags-projectile))
(advice-add 'romacs-agent-start :before #'my/tags-agent)

;;; jump.el ends here
