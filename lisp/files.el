;;; files.el --- Finding files and opening the web  -*- lexical-binding: t; -*-

(defun fatfingererr/find-file-from-home ()
  "Find a file starting from the home directory, wherever this buffer is."
  (interactive)
  (let ((default-directory (file-name-as-directory (expand-file-name "~"))))
    (call-interactively #'find-file)))

(defun fatfingererr/open-google ()
  "Open Google in the default browser."
  (interactive)
  (browse-url "https://www.google.com"))

;;; files.el ends here
