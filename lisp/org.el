;;; org.el --- Org: editing, Babel and HTML export  -*- lexical-binding: t; -*-

(defun fatfingererr/org-inline-css-hook (exporter)
  "Give exported code blocks the theme's colours, for EXPORTER `html'."
  (when (eq exporter 'html)
    (setq org-html-head-extra
          (concat org-html-head-extra
                  (format "<style type=\"text/css\">\n pre.src {background-color: %s; color: %s;}</style>\n"
                          (face-background 'default) (face-foreground 'default))))))

(with-eval-after-load 'org
  (setq org-export-babel-evaluate nil
        org-startup-indented t          ; indent by outline level
        org-imenu-depth 3               ; imenu down to third-level headings
        org-src-fontify-natively t
        org-src-tab-acts-natively t
        org-confirm-babel-evaluate nil)
  (add-hook 'org-babel-after-execute-hook #'org-display-inline-images)
  (add-hook 'org-export-before-processing-hook #'fatfingererr/org-inline-css-hook))

(defun fatfingererr/org-file-from-subtree ()
  "Cut the subtree at point into TASK.org at the project's root."
  (interactive)
  (require 'org)
  (org-back-to-heading)
  (let ((filename (expand-file-name "TASK.org" (project-root (project-current t)))))
    (org-cut-subtree)
    (with-temp-file filename
      (org-mode)
      (yank))))

;;; org.el ends here
