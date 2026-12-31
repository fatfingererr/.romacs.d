;;; snippets.el --- yasnippet, with the snippets kept in this repository  -*- lexical-binding: t; -*-

;; The snippets live in snippets/MODE/, carried over from the Spacemacs
;; config.  `yas-new-snippet' saves new ones there too, so Git keeps them.
;; Named snippets.el, not yasnippet.el: a file named after the package can set
;; off `eval-after-load' forms keyed on the package's file name.

(defun my/yas-agent-input ()
  "Turn on yasnippet in an agent chat's composer.
`yas-global-mode' passes over buffers whose name starts with a space
\(`yas-temp-buffer-p'), and the composer's is \" *agent-composer:ID*\"."
  (yas-minor-mode 1))

(use-package yasnippet
  :vc (:url "https://github.com/joaotavora/yasnippet")
  :config
  (setq yas-snippet-dirs (list (expand-file-name "snippets" my/config-directory)))
  (yas-global-mode 1)
  ;; Prompt snippets live in snippets/romacs-agent-composer-mode/.
  (add-hook 'romacs-agent-composer-mode-hook #'my/yas-agent-input)
  ;; The hook reaches composers made from now on; turn it on in those already
  ;; open too, so a reload (M-m f e R) reaches running chats.
  (dolist (buffer (buffer-list))
    (with-current-buffer buffer
      (when (derived-mode-p 'romacs-agent-composer-mode)
        (my/yas-agent-input)))))

;;; snippets.el ends here
