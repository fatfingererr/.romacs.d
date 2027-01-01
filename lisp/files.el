;;; files.el --- Finding files and opening the web  -*- lexical-binding: t; -*-

(defun my/find-home-file ()
  "Find a file starting from the home directory, wherever this buffer is."
  (interactive)
  (let ((default-directory (file-name-as-directory (expand-file-name "~"))))
    (call-interactively #'find-file)))

(defun my/copy-file-path ()
  "Copy the current buffer's absolute file path and display it.
Use M-m c p, then C-y to paste the path from the kill ring.
Signal a user error if the buffer does not visit a file."
  (interactive)
  (unless buffer-file-name
    (user-error "This buffer does not visit a file"))
  (let ((path (expand-file-name buffer-file-name)))
    (kill-new path)
    (message "Copied %s" path)))

(defun my/open-init ()
  "Open the init.el in the personal Romacs configuration directory."
  (interactive)
  (find-file (expand-file-name "init.el" my/config-directory)))


(defun my/reload-init ()
  "Reload the Romacs startup file and rebuild the personal keymap.
Use M-m f e R to pick up saved settings and commands.
Existing values initialized with `defvar' persist across reloads."
  (interactive)
  (load user-init-file nil t)
  (message "Reloaded %s" user-init-file))

(defun my/open-google ()
  "Open Google in the default browser."
  (interactive)
  (browse-url "https://www.google.com"))

(defun my/copy-fenced ()
  "Copy the backtick-fenced block at point to the kill ring.
Use M-m f e c or M-x my/copy-fenced with point on either fence
or in the body.  Preserve indentation and newlines in the body.
Accept an optional language on the opening fence.  Signal a user
error if point is outside a complete block."
  (interactive)
  (let ((pos (point)) body)
    (save-excursion
      (save-restriction
        (widen)
        (goto-char (point-min))
        (while (and (not body)
                    (re-search-forward "^ *\\(```+\\)[^`\n]*$" nil t)
                    (<= (line-beginning-position) pos))
          (let* ((open (line-beginning-position))
                 (size (length (match-string 1)))
                 (close (format "^ *`\\{%d,\\}[ \t]*$" size))
                 (beg (line-beginning-position 2)))
            (when (re-search-forward close nil t)
              (when (<= open pos (point))
                (setq body (buffer-substring-no-properties
                            beg (line-beginning-position)))))))))
    (unless body (user-error "Point is outside a complete backtick fence"))
    (kill-new body)
    (message "Copied fenced block")))

(defun my/select-block ()
  "Select the contiguous nonblank lines around point.
Use M-m x s to move point to the first line and activate the region
through the end of the last line.  Lines containing only spaces or
tabs separate blocks.  Signal a user error on a blank line."
  (interactive)
  (let ((blank "^[ \t]*$") beg end)
    (save-excursion
      (beginning-of-line)
      (when (looking-at-p blank)
        (user-error "Point is on a blank line"))
      (setq beg (if (re-search-backward blank nil t)
                    (line-beginning-position 2)
                  (point-min)))
      (goto-char beg)
      (setq end (if (re-search-forward blank nil t)
                    (line-end-position 0)
                  (point-max))))
    (goto-char beg)
    (push-mark end t t)))

;;; files.el ends here
