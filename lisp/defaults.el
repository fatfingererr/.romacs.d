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
  (defun my/git-gnu-tools ()
    "Locate the matching Bash, GNU find and grep shipped beside Git for Windows."
    (when-let* ((git (executable-find "git.exe"))
                (bin (file-name-directory git)))
      (let* ((base (expand-file-name "../" bin))
             (tools (mapcar (lambda (p) (expand-file-name p base))
                            '("bin/bash.exe" "usr/bin/find.exe" "usr/bin/grep.exe"))))
        (and (seq-every-p #'file-executable-p tools) tools))))

  (defun my/xref-gnu-find (search regexp files dir ignores &optional delimited)
    (if-let* ((tools (and (not (file-remote-p dir)) (my/git-gnu-tools))))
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
    (advice-add 'xref-matches-in-directory :around #'my/xref-gnu-find)))


(defun my/kill-temp-buffer (kill &optional buffer-or-name)
  "Call KILL on BUFFER-OR-NAME, skipping queries for buffers prefixed *temp*.
BUFFER-OR-NAME defaults to the current buffer.  The C-x k binding for `kill-buffer' also uses this rule."
  (let ((buf (if buffer-or-name (get-buffer buffer-or-name) (current-buffer))))
    (if (and (buffer-live-p buf) (string-prefix-p "*temp*" (buffer-name buf)))
        (with-current-buffer buf
          (let ((kill-buffer-query-functions nil))
            (funcall kill buf)))
      (funcall kill buffer-or-name))))

(advice-add 'kill-buffer :around #'my/kill-temp-buffer)

(defun my/kill-temp-ask (ask buffer)
  "Kill a *temp* BUFFER directly, or call ASK for other buffers.
This skips the confirmation in `kill-some-buffers' and related commands."
  (if (and (buffer-live-p buffer) (string-prefix-p "*temp*" (buffer-name buffer)))
      (kill-buffer buffer)
    (funcall ask buffer)))

(advice-add 'kill-buffer-ask :around #'my/kill-temp-ask)

(defun my/kill-temp-save (ask buffer)
  "Allow killing a modified *temp* BUFFER without asking or saving it.
Call ASK for other buffers so their save and discard prompts still apply."
  (if (and (buffer-live-p buffer) (string-prefix-p "*temp*" (buffer-name buffer)))
      t
    (funcall ask buffer)))

(advice-add 'kill-buffer--possibly-save :around #'my/kill-temp-save)

;;; defaults.el ends here
