;;; keys.el --- Every personal key, in one place  -*- lexical-binding: t; -*-

;; M-m is the leader, as Spacemacs's Emacs-style leader (`back-to-indentation'
;; it replaces is also M-x away).  Groups keep the old M-n mnemonics:
;;
;;   a agent   b browse   f file   i insert   j jump   w window and view   x misc
;;
;; M-n itself is "next" in Romacs's agent chats and prompts, so it would not
;; reach these keys there.  Groups still waiting for their packages: h help
;; (popup dictionary), t timeclock (not in Romacs).

(defvar fatfingererr/leader-map nil
  "Personal keys under M-m.")

;; Built afresh on every load, not with `defvar-keymap': its `defvar' keeps
;; the old map on a reload (M-m f e R), so a key added here would not appear.
(setq fatfingererr/leader-map
 (define-keymap
  ;; a: agent
  "a t" #'fatfingererr/agent-toggle-tool-activity
  ;; b: browse
  "b p" #'browse-url-at-point
  "b o" #'fatfingererr/open-google
  ;; f: file (Spacemacs SPC f f, and SPC f e R to reload the config)
  "f f" #'fatfingererr/find-file-from-home
  "f e d" #'fatfingererr/open-init
  "f e R" #'fatfingererr/reload-init
  "f e t" #'fatfingererr/runtime-tree
  ;; i: insert
  "i t" #'fatfingererr/timestamp
  "i r" #'fatfingererr/update-revision
  "i s" #'yas-insert-snippet                ; Spacemacs M-n i s
  "i S n" #'yas-new-snippet                 ; Spacemacs M-n i S n
  "i e e" #'fatfingererr/insert-emoticon
  "i e 1" #'fatfingererr/emoticon-happy
  "i e 2" #'fatfingererr/emoticon-nothing
  "i e 3" #'fatfingererr/emoticon-cry
  "i e 4" #'fatfingererr/emoticon-haha
  "i e 5" #'fatfingererr/emoticon-shock
  "i e 6" #'fatfingererr/emoticon-fuck
  "i e 7" #'fatfingererr/emoticon-hehehe
  "i e 8" #'fatfingererr/emoticon-smoke
  "i e 9" #'fatfingererr/emoticon-hit
  "i e 0" #'fatfingererr/emoticon-helpless
  ;; j: jump (built-in imenu in place of the imenu-list package)
  "j i" #'imenu
  ;; w: window and view
  "w f e" #'fatfingererr/follow-tail-on     ; e: enable
  "w f d" #'fatfingererr/follow-tail-off    ; d: disable
  ;; x: misc
  "x s" #'mark-paragraph                    ; the block point is in
  "x a ;" #'fatfingererr/align-repeat-semicolon
  "x a ," #'fatfingererr/align-repeat-comma))
(keymap-global-set "M-m" fatfingererr/leader-map)

;; Habits kept from Spacemacs, over Emacs's own keys.
(keymap-global-set "C-b" #'fixup-whitespace)   ; was `backward-char'
(keymap-global-set "C-x 2" #'fatfingererr/split-window-below-and-focus)
(keymap-global-set "C-x 3" #'fatfingererr/split-window-right-and-focus)
;; Use the same window order regardless of which window has focus.
(dolist (number (number-sequence 1 9))
  (let ((window-number number))
    (keymap-global-set (format "M-%d" window-number)
                       (lambda ()
                         (interactive)
                         (fatfingererr/select-numbered-window window-number)))))
(keymap-global-set "M-g TAB" #'fatfingererr/quick-goto-define)
(keymap-global-set "M-g h" #'fatfingererr/goto-function-line)
(keymap-global-set "M-g d" #'fatfingererr/goto-define)
(keymap-global-set "M-g f" #'fatfingererr/goto-function)

(defvar-local fatfingererr/markdown-edit-read-only nil)
(put 'fatfingererr/markdown-edit-read-only 'permanent-local t)

(defun fatfingererr/markdown-toggle-view ()
  "Switch between editing Markdown and reading it in the same buffer."
  (interactive)
  (if (derived-mode-p 'romacs-markdown-view-mode)
      (progn
        (romacs-markdown-mode)
        (setq buffer-read-only fatfingererr/markdown-edit-read-only))
    (setq fatfingererr/markdown-edit-read-only buffer-read-only)
    (romacs-markdown-view-mode)))

(with-eval-after-load 'romacs-markdown-mode
  (keymap-set romacs-markdown-mode-map "C-c v"
              #'fatfingererr/markdown-toggle-view))

;; Transcript text has its own keymap. The composer keeps its send key.
(with-eval-after-load 'romacs-agent-log
  (keymap-set romacs-agent-log-mode-map "C-m" #'romacs-agent-log-composer)
  (keymap-set romacs-agent-log-transcript-map "C-m" #'romacs-agent-log-composer))

;;; keys.el ends here
