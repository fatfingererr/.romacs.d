;;; command-history.el --- Review keyboard commands -*- lexical-binding: t; -*-

(defconst my/cmd-hist-buffer "*Command History*")

(defvar my/cmd-hist-ignore
  '(self-insert-command org-self-insert-command
    backward-char forward-char previous-line next-line
    beginning-of-line end-of-line move-beginning-of-line move-end-of-line
    delete-char delete-backward-char backward-delete-char-untabify
    newline recenter recenter-top-bottom
    universal-argument universal-argument-more handle-switch-frame
    my/cmd-hist-mode my/cmd-hist-show)
  "Commands omitted from the keyboard command history.")

(defun my/cmd-hist-record ()
  "Record the current shortcut and command, excluding minibuffer input."
  (when (and (symbolp this-command) this-command
             (not (minibufferp))
             (not (active-minibuffer-window))
             (not (equal (buffer-name) my/cmd-hist-buffer))
             (not (memq this-command my/cmd-hist-ignore)))
    (let ((keys (this-command-keys-vector))
          (command this-command))
      (when (and (> (length keys) 0)
                 (or (not (= (length keys) 1))
                     (not (characterp (aref keys 0)))
                     (< (aref keys 0) 32)
                     (= (aref keys 0) 127)
                     (event-modifiers (aref keys 0))))
        (let ((entry (format "%-18s %s" (key-description keys) command)))
          (with-current-buffer (get-buffer-create my/cmd-hist-buffer)
            (let ((inhibit-read-only t))
              (buffer-disable-undo)
              (goto-char (point-max))
              (forward-line -1)
              (if (looking-at (concat (regexp-quote entry)
                                      "\\(?:  \\[\\([0-9]+\\) times\\]\\)?$"))
                  (let ((count (1+ (string-to-number (or (match-string 1) "1")))))
                    (replace-match (format "%s  [%d times]" entry count) t t))
                (goto-char (point-max))
                (insert entry "\n")))))))))

(define-minor-mode my/cmd-hist-mode
  "Record keyboard commands in a session-local buffer."
  :global t
  (if my/cmd-hist-mode
      (add-hook 'pre-command-hook #'my/cmd-hist-record)
    (remove-hook 'pre-command-hook #'my/cmd-hist-record)))

(defun my/cmd-hist-show ()
  "Show the recorded shortcuts and commands."
  (interactive)
  (let ((buffer (get-buffer-create my/cmd-hist-buffer)))
    (with-current-buffer buffer
      (unless (eq major-mode 'special-mode)
        (special-mode))
      (goto-char (point-max)))
    (pop-to-buffer buffer)))

(my/cmd-hist-mode 1)

;;; command-history.el ends here
