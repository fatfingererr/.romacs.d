;;; romacs-prompt-install.el --- Apply the Windows prompt fix -*- lexical-binding: t; -*-

(require 'cl-lib)
(require 'subr-x)

;; Defaults are relative to USERPROFILE. Set ROMACS_WINDOWS_REPO or
;; ROMACS_PROMPT_BUNDLE if either file or directory lives elsewhere.

(let* ((profile (getenv "USERPROFILE"))
       (profile (and profile (not (string-empty-p profile)) profile))
       (repo (or (getenv "ROMACS_WINDOWS_REPO")
                 (and profile (expand-file-name "romacs-windows" profile))))
       (bundle-path (or (getenv "ROMACS_PROMPT_BUNDLE")
                        (and profile
                             (expand-file-name
                              ".romacs.d/romacs-windows-prompt-fix.bundle" profile))))
       (default-directory
        (if (and repo (not (string-empty-p repo)) (file-directory-p repo))
            (file-name-as-directory (expand-file-name repo))
          (user-error "Checkout missing under USERPROFILE. Set ROMACS_WINDOWS_REPO to override")))
       (old "5edcde44a")
       (new "0e4c72d07")
       (branch "refs/heads/windows/master")
       (bundle
        (if (and bundle-path (not (string-empty-p bundle-path))
                 (file-regular-p bundle-path) (file-readable-p bundle-path))
            (expand-file-name bundle-path)
          (user-error "Bundle missing under USERPROFILE. Set ROMACS_PROMPT_BUNDLE to override"))))
  (cl-labels ((git (&rest args)
                (with-temp-buffer
                  (let ((status (apply #'process-file "git" nil '(t t) nil args)))
                    (unless (eq status 0)
                      (error "Git %s failed: %s" (car args) (buffer-string)))
                    (string-trim (buffer-string))))))
    (let ((base (git "rev-parse" old)))
      (unless (equal (git "rev-parse" branch) base)
        (error "windows/master moved"))
      (when (string-match-p (concat "^branch " branch "$")
                            (git "worktree" "list" "--porcelain"))
        (error "windows/master is checked out"))
      (git "-c" "gc.auto=0" "fetch" "--no-tags" "--no-write-fetch-head"
           bundle "refs/heads/windows-master-prompt-fix")
      (let ((head (git "rev-parse" new)))
        (unless (equal (git "rev-parse" (concat head "^")) base)
          (error "Unexpected parent"))
        (git "update-ref" "-m" "Apply minibuffer exit-hook fix" branch head base)
        (princ (git "log" "-1" "--oneline" branch))))))
