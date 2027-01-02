;;; packages.el --- Third-party packages, installed from Git  -*- lexical-binding: t; -*-

;; Each package module declares its package with `use-package' and `:vc', the
;; package's Git repository.  The first start clones what is missing into
;; ~/.config/romacs/elpa, outside this repository; later starts load it.
;;
;; Why Git and not MELPA: Romacs's Windows build makes no network connections
;; of its own yet, so package.el cannot fetch archives there.  `:vc' runs git,
;; which connects by itself.

(require 'package)
(require 'use-package)

;; In a running session (after startup), romacs-package.el sends package work
;; to a worker VM, and fetches the archive lists in one before any install.
;; Romacs's Windows build has no worker VMs yet, so a package installed after
;; startup (by `load'ing the init again, M-m f e R) fails with "worker VMs are
;; not available on this system yet".  On Windows, run that work in place, as
;; startup and batch do; the session waits for the clone.  Drop this once the
;; Windows build spawns workers.
(when (eq system-type 'windows-nt)
  (with-eval-after-load 'romacs-package
    (advice-add 'romacs-package--session-p :override #'ignore)))

;; Without network connections every install first tries, and fails, to fetch
;; the ELPA archive lists, and says so twice per archive.  No archives, no
;; attempt: `:vc' needs none.  They come back by themselves once Romacs
;; connects (its Windows build does not offer IPv4 sockets yet).
(unless (featurep 'make-network-process '(:family ipv4))
  (setq package-archives nil))

(use-package textui
  :vc (:url "https://github.com/yibie/textui"))

;; The Web console can still show a plain URL if installation fails.
(when (eq system-type 'windows-nt)
  (condition-case err
      (use-package qrencode
        :vc (:url "https://github.com/ruediger/qrencode-el" :rev "v1.6")
        :defer t)
    (error (message "QR encoder unavailable: %s" (error-message-string err)))))

(use-package md-mode
  :vc (:url "https://github.com/yibie/md-mode")
  :mode ("\\.md\\'" . md-mode)
  :hook (md-mode . visual-line-mode)
  :custom (md-render-wrap-lines t))

(with-eval-after-load 'romacs-markdown-mode
  (setq auto-mode-alist
        (delete '("\\.md\\'" . romacs-markdown-mode) auto-mode-alist)))

;; Romacs on Windows installs from Git because its package archives are offline.
(use-package dash
  :vc (:url "https://github.com/magnars/dash.el"
       :ignored-files ("dash-functional.el")))
(use-package s :vc (:url "https://github.com/magnars/s.el"))
(use-package avy :vc (:url "https://github.com/abo-abo/avy"))
(use-package ace-window :vc (:url "https://github.com/abo-abo/ace-window"))
(use-package lv
  :vc (:url "https://github.com/abo-abo/hydra" :ignored-files ("hydra.el")))
(use-package hydra :vc (:url "https://github.com/abo-abo/hydra"))
(use-package ht :vc (:url "https://github.com/Wilfred/ht.el"))
(use-package pfuture :vc (:url "https://github.com/Alexander-Miller/pfuture"))
(use-package posframe :vc (:url "https://github.com/tumashu/posframe"))
(use-package cfrs :vc (:url "https://github.com/Alexander-Miller/cfrs"))

(defvar my/tree-dirty-paths nil
  "File paths currently annotated as unsaved in Treemacs.")

(defvar my/tree-dirty-timer nil
  "Idle timer that refreshes unsaved marks in visible Treemacs windows.")

(defun my/tree-dirty ()
  "Refresh the unsaved asterisks beside files in visible Treemacs windows."
  (let ((trees (seq-filter
                (lambda (b)
                  (and (get-buffer-window b t)
                       (with-current-buffer b (derived-mode-p 'treemacs-mode))))
                (buffer-list))))
    (when trees
      (let (paths)
        (dolist (b (buffer-list))
          (with-current-buffer b
            (when (and buffer-file-name (buffer-modified-p))
              (push (expand-file-name buffer-file-name) paths))))
        (let ((added (seq-difference paths my/tree-dirty-paths))
              (removed (seq-difference my/tree-dirty-paths paths)))
          (dolist (path added)
            (treemacs-set-annotation-suffix path " *" "unsaved"))
          (dolist (path removed)
            (treemacs-remove-annotation-suffix path "unsaved"))
          (when (or added removed)
            (dolist (b trees)
              (treemacs-apply-annotations-in-buffer b)))
          (setq my/tree-dirty-paths paths))))))

(defun my/project-tree ()
  "Toggle the Treemacs sidebar for the current project with M-m v t."
  (interactive)
  (require 'treemacs)
  (if (treemacs-get-local-window)
      (treemacs)
    (treemacs-add-and-display-current-project)
    (my/tree-dirty)))

(use-package treemacs
  :vc (:url "https://github.com/Alexander-Miller/treemacs" :lisp-dir "src/elisp")
  :commands treemacs
  :custom
  (treemacs-position 'left)
  (treemacs-width 45)
  (treemacs-no-png-images t)
  :config
  (treemacs-follow-mode 1)
  (treemacs-git-mode 'simple)
  (when (timerp my/tree-dirty-timer)
    (cancel-timer my/tree-dirty-timer))
  (setq my/tree-dirty-timer (run-with-idle-timer 0.5 t #'my/tree-dirty)))

;;; packages.el ends here
