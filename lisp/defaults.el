;;; defaults.el --- Editor defaults and file types  -*- lexical-binding: t; -*-

;; No auto-save files and no lock files (from the Spacemacs settings-emacs.el).
(setq auto-save-default nil
      create-lockfiles nil)

;; No spell checking.  Romacs turns `global-flyspell-mode' on by default, and
;; without a hunspell dictionary (none on this Windows machine) every buffer
;; says "No hunspell dictionary named en_US".
(global-flyspell-mode -1)

;; Async shell commands run without popping up their output buffer.
(add-to-list 'display-buffer-alist
             '("\\*Async Shell Command\\*.*" display-buffer-no-window))

;; C and C++ headers open in C++ mode.
(add-to-list 'auto-mode-alist '("\\.h\\'" . c++-mode))

;; The Python shell is IPython.
(setq python-shell-interpreter "ipython3")

;; Windows FIND.EXE cannot enumerate files. Use Git for Windows' GNU
;; find and Bash for xref directory searches, including Elisp references.
(when (eq system-type 'windows-nt)
  (defun fatfingererr/git-gnu-tools ()
    "Locate the matching Bash, GNU find and grep shipped beside Git for Windows."
    (when-let* ((git (executable-find "git.exe"))
                (bin (file-name-directory git)))
      (let* ((base (expand-file-name "../" bin))
             (tools (mapcar (lambda (p) (expand-file-name p base))
                            '("bin/bash.exe" "usr/bin/find.exe" "usr/bin/grep.exe"))))
        (and (seq-every-p #'file-executable-p tools) tools))))

  (defun fatfingererr/xref-with-gnu-find (search regexp files dir ignores &optional delimited)
    (if-let* ((tools (and (not (file-remote-p dir)) (fatfingererr/git-gnu-tools))))
        (progn
          (require 'grep)
          (defvar grep-host-defaults-alist)
          (defvar grep-find-use-xargs)
          (defvar grep-find-template)
          (let* ((shell-file-name (car tools))
                 (shell-command-switch "-c")
                 (exec-path (cons (file-name-directory (cadr tools)) exec-path))
                 ;; Keep cached host settings from overriding this local template.
                 (grep-host-defaults-alist nil)
                 (grep-find-use-xargs nil)
                 (grep-find-template
                  (format "%s -H <D> <X> -type f <F> -exec %s <C> -nH --null -e <R> {} +"
                          (shell-quote-argument (cadr tools) t)
                          (shell-quote-argument (caddr tools) t))))
            (funcall search regexp files dir ignores delimited)))
      (funcall search regexp files dir ignores delimited)))
  (with-eval-after-load 'xref
    (advice-add 'xref-matches-in-directory :around #'fatfingererr/xref-with-gnu-find)))


;;; defaults.el ends here
