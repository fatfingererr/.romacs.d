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

;;; packages.el ends here
