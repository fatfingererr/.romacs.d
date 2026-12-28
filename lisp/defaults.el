;;; defaults.el --- Editor defaults and file types  -*- lexical-binding: t; -*-

;; No auto-save files and no lock files (from the Spacemacs settings-emacs.el).
(setq auto-save-default nil
      create-lockfiles nil)

;; Async shell commands run without popping up their output buffer.
(add-to-list 'display-buffer-alist
             '("\\*Async Shell Command\\*.*" display-buffer-no-window))

;; C and C++ headers open in C++ mode.
(add-to-list 'auto-mode-alist '("\\.h\\'" . c++-mode))

;; The Python shell is IPython.
(setq python-shell-interpreter "ipython3")

;;; defaults.el ends here
