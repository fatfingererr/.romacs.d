;;; keys.el --- Every personal key, in one place  -*- lexical-binding: t; -*-

;; M-m is the leader, as Spacemacs's Emacs-style leader (`back-to-indentation'
;; it replaces is also M-x away).  Groups keep the old M-n mnemonics:
;;
;;   a agent   b browse   c copy   f file   i insert   j jump   w window and view   x misc
;;
;; M-n itself is "next" in Romacs's agent chats and prompts, so it would not
;; reach these keys there.  Groups still waiting for their packages: h help
;; (popup dictionary), t timeclock (not in Romacs).

(defvar my/leader-map nil
  "Personal keys under M-m.")

;; Built afresh on every load, not with `defvar-keymap': its `defvar' keeps
;; the old map on a reload (M-m f e R), so a key added here would not appear.
(setq my/leader-map
 (define-keymap
  ;; a: agent
  "a e" #'my/agent-run-line
  "a h" #'romacs-agent-chat-handoff
  "a t" #'my/agent-tool-view
  ;; b: browse
  "b p" #'browse-url-at-point
  "b o" #'my/open-google
  ;; c: copy
  "c p" #'my/copy-file-path
  ;; f: file (Spacemacs SPC f f, and SPC f e R to reload the config)
  "f f" #'my/find-home-file
  "f e d" #'my/open-init
  "f e c" #'my/copy-fenced
  "f e R" #'my/reload-init
  "f e t" #'my/runtime-tree
  ;; i: insert
  "i t" #'my/timestamp
  "i r" #'my/update-revision
  "i s" #'yas-insert-snippet                ; Spacemacs M-n i s
  "i S n" #'yas-new-snippet                 ; Spacemacs M-n i S n
  "i e e" #'my/insert-emoticon
  "i e 1" #'my/emoticon-happy
  "i e 2" #'my/emoticon-nothing
  "i e 3" #'my/emoticon-cry
  "i e 4" #'my/emoticon-haha
  "i e 5" #'my/emoticon-shock
  "i e 6" #'my/emoticon-fuck
  "i e 7" #'my/emoticon-hehehe
  "i e 8" #'my/emoticon-smoke
  "i e 9" #'my/emoticon-hit
  "i e 0" #'my/emoticon-helpless
  ;; j: jump (built-in imenu in place of the imenu-list package)
  "j i" #'imenu
  ;; w: window and view
  "w f e" #'my/follow-tail-on     ; e: enable
  "w f d" #'my/follow-tail-off    ; d: disable
  "w [" #'my/window-widen
  "w ]" #'my/window-narrow
  "w {" #'my/window-heighten
  "w }" #'my/window-shorten
  ;; x: misc
  "x s" #'my/select-block
  "x a ;" #'my/align-semicolon
  "x a ," #'my/align-comma))
(keymap-global-set "M-m" my/leader-map)
(keymap-global-set "C-c <left>"
                   (lambda ()
                     "Restore the previous window and buffer layout in this frame."
                     (interactive)
                     (my/layout-move 'my/layout-back 'my/layout-forward)))
(keymap-global-set "C-c <right>"
                   (lambda ()
                     "Restore the next window and buffer layout in this frame."
                     (interactive)
                     (my/layout-move 'my/layout-forward 'my/layout-back)))

;; Habits kept from Spacemacs, over Emacs's own keys.
(keymap-global-set "C-b" #'fixup-whitespace)   ; was `backward-char'
(keymap-global-set "C-x 2" #'my/split-below-focus)
(keymap-global-set "C-x 3" #'my/split-right-focus)
;; Use the same window order regardless of which window has focus.
(dolist (number (number-sequence 1 9))
  (let ((window-number number))
    (keymap-global-set (format "M-%d" window-number)
                       (lambda ()
                         (interactive)
                         (my/window-select
                          window-number current-prefix-arg)))))
(keymap-global-set "M-g TAB" #'my/quick-goto-define)
(keymap-global-set "M-g h" #'my/goto-fn-line)
(keymap-global-set "M-g d" #'my/goto-define)
(keymap-global-set "M-g f" #'my/goto-function)

(defvar-local my/md-edit-readonly nil)
(put 'my/md-edit-readonly 'permanent-local t)

(defun my/md-toggle-view ()
  "Switch between editing Markdown and reading it in the same buffer."
  (interactive)
  (if (derived-mode-p 'romacs-markdown-view-mode)
      (progn
        (romacs-markdown-mode)
        (setq buffer-read-only my/md-edit-readonly))
    (setq my/md-edit-readonly buffer-read-only)
    (romacs-markdown-view-mode)))

(with-eval-after-load 'romacs-markdown-mode
  (keymap-set romacs-markdown-mode-map "C-c v"
              #'my/md-toggle-view))

;; Transcript text has its own keymap. The composer keeps its send key.
(with-eval-after-load 'romacs-agent-log
  (keymap-set romacs-agent-log-mode-map "C-m" #'romacs-agent-log-composer)
  (keymap-set romacs-agent-log-transcript-map "C-m" #'romacs-agent-log-composer))


(defun my/agent-cmd-finish ()
  "Make the finished agent terminal read-only and let q close its window."
  (read-only-mode 1)
  (use-local-map (copy-keymap (current-local-map)))
  (local-set-key (kbd "q") #'quit-window))

(defun my/agent-run-line ()
  "Run the current transcript line in a new interactive terminal."
  (interactive)
  (unless (derived-mode-p 'romacs-agent-log-mode)
    (user-error "Use this command in an agent transcript"))
  (let* ((block (romacs-agent-log--code-at (point)))
         (bol (line-beginning-position))
         (eol (line-end-position))
         (range (when block
                  (seq-find (lambda (r) (<= bol (car r) eol))
                            (plist-get block :lines))))
         (language (downcase (or (plist-get block :language) "")))
         (line (string-trim (buffer-substring-no-properties
                             (if range (car range) bol)
                             (if range (cdr range) eol))))
         (tick (string 96)))
    (when (or (string-empty-p line)
              (and block (not range))
              (and (not block) (string-prefix-p (make-string 3 96) line)))
      (user-error "Move point to a command line"))
    (when (and (not block) (> (length line) 2)
               (string-prefix-p tick line) (string-suffix-p tick line))
      (setq line (string-trim (substring line 1 -1))))
    (when (string-empty-p line)
      (user-error "Move point to a command line"))
    (let* ((bash (member language '("bash" "sh" "shell")))
           (git-bash (when-let* ((pf (getenv "ProgramFiles")))
                       (expand-file-name "Git/bin/bash.exe" pf)))
           (program (if bash
                        (or (and git-bash (file-executable-p git-bash) git-bash)
                            (executable-find "bash")
                            (user-error "Bash is unavailable"))
                      (or (executable-find "powershell.exe")
                          (user-error "PowerShell is unavailable"))))
           (args (if bash
                     (list "-c" line)
                   (list "-NoLogo" "-NoProfile" "-EncodedCommand"
                         (base64-encode-string
                          (encode-coding-string line 'utf-16le) t)))))
      (with-current-buffer
          (romacs-term-create-command-buffer
           "*agent-command*" program args (romacs-agent-log-links--base-dir)
           (max 20 (window-body-width)) (max 5 (window-body-height)) t)
        (if romacs-term--exit-notified
            (my/agent-cmd-finish)
          (add-hook 'romacs-term-exit-hook #'my/agent-cmd-finish nil t))))))

(defun my/local-file-p (file)
  "Return non-nil when FILE can be visited as text or an image."
  (and (not (file-remote-p file))
       (file-readable-p file)
       (or (file-directory-p file)
           (and (file-regular-p file)
                (not (member (downcase (or (file-name-extension file) ""))
                             '("exe" "doc" "docx" "ppt" "pptx" "xls" "xlsx")))
                (or (image-type-from-file-name file)
                    (with-temp-buffer
                      (set-buffer-multibyte nil)
                      (insert-file-contents-literally file nil 0 8192)
                      (goto-char (point-min))
                      (not (search-forward (string 0) nil t))))))))

(defun my/open-target ()
  "Use M-o to visit a readable local text file at point in Romacs.
Recognize chat and Markdown links, Dired entries and paths at point.
Open other targets with `my/open-external'."
  (interactive)
  (require 'ffap)
  (let* ((link (cond ((derived-mode-p 'romacs-agent-log-mode)
                      (or (romacs-agent-log-links-at (point))
                          (romacs-agent-log-links--target-at (point))))
                     ((derived-mode-p 'romacs-markdown-mode)
                      (romacs-markdown-link-at (point)))))
         (target (or (nth 3 link)
                     (and (derived-mode-p 'dired-mode)
                          (dired-get-filename nil t))
                     (ffap-guesser)))
         (file (when (and (stringp target) (not (ffap-url-p target)))
                 (expand-file-name
                  target (if (derived-mode-p 'romacs-agent-log-mode)
                             (romacs-agent-log-links--base-dir)
                           default-directory)))))
    (if (and file (my/local-file-p file))
        (find-file file)
      (call-interactively #'my/open-external))))

(keymap-global-set "M-o" #'my/open-target)

;; Start after the keymap is ready so the helper sees the final bindings.
(when (eq system-type 'windows-nt)
  (load (expand-file-name "romacs-english-keyboard.el"
                          (file-name-directory load-file-name)) nil t t)
  (romacs-english-keyboard-start))

;;; keys.el ends here
