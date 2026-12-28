;;; editing.el --- Timestamps, revision lines and alignment  -*- lexical-binding: t; -*-

(defconst fatfingererr/timestamp-format "%Y-%m-%d %a %H:%M:%S"
  "How timestamps are written, as Excel shows them.")

(defun fatfingererr/timestamp ()
  "Insert the current time at point."
  (interactive)
  (insert (format-time-string fatfingererr/timestamp-format)))

(defun fatfingererr/update-revision ()
  "Rewrite this `;; TIME , Last revision: OLD' comment line with the current
time, keeping the time it had as the last revision."
  (interactive)
  (let* ((line (thing-at-point 'line t))
         (old (or (nth 1 (split-string (car (split-string line ",")) ";;")) ""))
         (new (format-time-string fatfingererr/timestamp-format)))
    (delete-region (line-beginning-position) (line-beginning-position 2))
    (insert (concat ";; " new " , Last revision:" old "\n"))
    (forward-line -1)))

(defun fatfingererr/align-repeat (beg end separator)
  "Align every SEPARATOR between BEG and END into columns, with spaces."
  (let ((indent-tabs-mode nil))
    (align-regexp beg end (concat "\\(\\s-*\\)" (regexp-quote separator)) 1 1 t)))

(defun fatfingererr/align-repeat-semicolon (beg end)
  "Align the semicolons of the region into columns."
  (interactive "r")
  (fatfingererr/align-repeat beg end ";"))

(defun fatfingererr/align-repeat-comma (beg end)
  "Align the commas of the region into columns."
  (interactive "r")
  (fatfingererr/align-repeat beg end ","))

;;; editing.el ends here
