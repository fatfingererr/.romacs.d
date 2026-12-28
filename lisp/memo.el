;;; memo.el --- A memo in this directory, opened at startup  -*- lexical-binding: t; -*-

;; memo.org sits beside init.el and is ignored by Git: this repository is
;; public, and a memo is private.

(defconst fatfingererr/memo-file (expand-file-name "memo.org" fatfingererr/config-directory)
  "The memo Romacs opens at startup.")

(setq initial-buffer-choice fatfingererr/memo-file)

;; On a reload after startup (M-m f e R), open the memo in the background if
;; it is not open: no window switches to it.  An open memo is left as it is.
(when after-init-time
  (find-file-noselect fatfingererr/memo-file))

;;; memo.el ends here
