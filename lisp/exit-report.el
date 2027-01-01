;;; exit-report.el --- Previous Romacs process diagnostics -*- lexical-binding: t; -*-

(defun my/exit-report ()
  "Open the newest abnormal Romacs exit in a read-only report buffer.
Interactively, display the newest report again. At startup, display each
report once and keep the original output files for later debugging."
  (interactive)
  (when-let* ((local (getenv "LOCALAPPDATA"))
              (dir (expand-file-name "romacs/exit-reports" local))
              ((file-directory-p dir))
              (status (car (last (directory-files dir t "\\.status\\'")))))
    (let* ((base (file-name-sans-extension status))
           (seen (concat base ".seen")))
      (when (or (called-interactively-p 'interactive) (not (file-exists-p seen)))
        (let ((buffer (get-buffer-create "*Romacs Exit Report*")))
          (with-current-buffer buffer
            (let ((inhibit-read-only t)
                  (coding-system-for-read 'utf-8))
              (erase-buffer)
              (insert "Romacs exited with status ")
              (insert-file-contents status)
              (goto-char (point-max))
              (dolist (suffix '(".log" ".stdout"))
                (let ((file (concat base suffix)))
                  (when (file-readable-p file)
                    (insert "\n" file "\n\n")
                    (insert-file-contents file)
                    (goto-char (point-max)))))
              (goto-char (point-min))
              (special-mode)))
          (pop-to-buffer buffer)
          (write-region "" nil seen nil 'silent))))))

(defun my/show-exit-report ()
  "Display an unread exit report after the startup windows are arranged."
  (condition-case err
      (my/exit-report)
    (error (message "Could not open Romacs exit report: %s"
                    (error-message-string err)))))

(add-hook 'window-setup-hook #'my/show-exit-report t)
