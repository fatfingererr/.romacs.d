;;; files.el --- Finding files and opening the web  -*- lexical-binding: t; -*-

(defun my/find-home-file ()
  "Find a file starting from the home directory, wherever this buffer is."
  (interactive)
  (let ((default-directory (file-name-as-directory (expand-file-name "~"))))
    (call-interactively #'find-file)))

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

;;; files.el ends here
