;;; jump.el --- Jump between C++ declarations and definitions  -*- lexical-binding: t; -*-

;; For C++ sources that define members as `Class::name(...)'.

(defun fatfingererr/goto-define ()
  "On a `Class::name(' line, jump to the first place NAME occurs in the buffer."
  (interactive)
  (beginning-of-line)
  (search-forward "::")
  (let ((name (buffer-substring-no-properties (point) (1- (search-forward "(")))))
    (goto-char (point-min))
    (search-forward name)
    (recenter-top-bottom)))

(defun fatfingererr/goto-function-line ()
  "Jump back to the previous `::' line, the definition point is in."
  (interactive)
  (search-backward "::"))

(defun fatfingererr/quick-goto-define ()
  "From inside a definition, jump to where its name is first used."
  (interactive)
  (fatfingererr/goto-function-line)
  (fatfingererr/goto-define))

(defun fatfingererr/goto-function ()
  "On a declaration `TYPE name(', jump to its last `::name' definition."
  (interactive)
  (back-to-indentation)
  (search-forward " ")
  (let ((name (buffer-substring-no-properties (point) (1- (search-forward "(")))))
    (goto-char (point-max))
    (search-backward (concat "::" name))
    (recenter-top-bottom)))

;;; jump.el ends here
