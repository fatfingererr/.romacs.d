;;; telegram.el --- RTG terminal launcher  -*- lexical-binding: t; -*-

(declare-function romacs-term-create-command-buffer "romacs-term"
                  (name program args directory cols rows &optional focus))
(declare-function romacs-term-input-mode "romacs-term" ())
(declare-function romacs-term-leave "romacs-term" ())

(defun my/tg-free (&optional event)
  "Switch Telegram to free mode before looking up Ctrl or Meta EVENT.
When called from the command hook, use the command's first event."
  (let ((key (or event (seq-first (this-command-keys-vector)))))
    (when (and key (eq (window-buffer (selected-window)) (current-buffer))
               (eq (romacs-term-input-mode) 'input)
               (or (memq 'control (event-modifiers key))
                   (memq 'meta (event-modifiers key))))
      (romacs-term-leave))))

(defun my/tg-keys ()
  "Keep Ctrl and Meta chords in Romacs in the current Telegram terminal."
  (add-hook 'romacs--key-read-functions #'my/tg-free nil t)
  ;; A local command hook also makes the native input fast path defer to Lisp.
  (add-hook 'pre-command-hook #'my/tg-free nil t))

(defun my/telegram ()
  "Open the Rust Telegram client RTG in a Romacs terminal.
Reuse the existing Telegram terminal while its buffer is open.
Ctrl or Meta chords enter Romacs free mode. Use C-c C-j to resume
RTG input or C-q to send a single reserved key directly to RTG."
  (interactive)
  (if-let* ((buffer (get-buffer "*Telegram*")))
      (pop-to-buffer buffer)
    (let* ((local (expand-file-name "bin/rtg/rtg.exe" my/config-directory))
           (program (or (and (file-executable-p local) local)
                        (executable-find "rtg")
                        (user-error "RTG is required. See docs/telegram.md")))
           (powershell (and (eq system-type 'windows-nt)
                            (executable-find "powershell.exe")))
           (args (when powershell
                   (list "-NoLogo" "-NoProfile" "-File"
                         (expand-file-name "scripts/rtg-terminal.ps1" my/config-directory)
                         program))))
      (require 'romacs-term)
      (let ((buffer (romacs-term-create-command-buffer
                     "*Telegram*" (or powershell program) args my/config-directory
                     (window-body-width) (window-body-height))))
        (with-current-buffer buffer
          (my/tg-keys))
        (switch-to-buffer buffer)))))

(when-let* ((buffer (get-buffer "*Telegram*")))
  (with-current-buffer buffer
    (when (derived-mode-p 'romacs-term-mode)
      (my/tg-keys))))
