;;; files.el --- Finding files and opening the web  -*- lexical-binding: t; -*-

(defun fatfingererr/find-file-from-home ()
  "Find a file starting from the home directory, wherever this buffer is."
  (interactive)
  (let ((default-directory (file-name-as-directory (expand-file-name "~"))))
    (call-interactively #'find-file)))

(defun fatfingererr/open-init ()
  "Open the init.el in the personal Romacs configuration directory."
  (interactive)
  (find-file (expand-file-name "init.el" fatfingererr/config-directory)))


(defun fatfingererr/reload-init ()
  "Load the init file again, as Spacemacs's SPC f e R reloads its config.
Settings made with `setq' take the new values; variables made with
`defvar', and settings since deleted, keep what they had until a restart."
  (interactive)
  (load user-init-file nil t)
  (message "Reloaded %s" user-init-file))

(defun fatfingererr/open-google ()
  "Open Google in the default browser."
  (interactive)
  (browse-url "https://www.google.com"))

;;; files.el ends here
