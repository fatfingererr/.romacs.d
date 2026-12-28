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
(when (and (eq system-type 'windows-nt)
           (file-executable-p "C:/Program Files/Git/bin/bash.exe")
           (file-executable-p "C:/Program Files/Git/usr/bin/find.exe")
           (executable-find "grep"))
  (defun fatfingererr/xref-with-gnu-find (search regexp files dir ignores &optional delimited)
    (if (file-remote-p dir)
        (funcall search regexp files dir ignores delimited)
      (require 'grep)
      (let ((shell-file-name "C:/Program Files/Git/bin/bash.exe")
            (shell-command-switch "-c")
            (grep-find-use-xargs nil)
            (grep-find-template
             "'C:/Program Files/Git/usr/bin/find.exe' -H <D> <X> -type f <F> -exec grep <C> -nH --null -e <R> {} +"))
        (funcall search regexp files dir ignores delimited))))
  (with-eval-after-load 'xref
    (advice-add 'xref-matches-in-directory :around #'fatfingererr/xref-with-gnu-find)))


;;; defaults.el ends here
