;;; keys.el --- Every personal key, in one place  -*- lexical-binding: t; -*-

;; M-m is the leader, as Spacemacs's Emacs-style leader (`back-to-indentation'
;; it replaces is also M-x away).  Groups keep the old M-n mnemonics:
;;
;;   a agent   b browse   c copy   f file   i insert   j jump   p project   v view   w window and view   x misc   y next buffer   z previous buffer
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
  ;; p: project
  "p k" #'my/kg-tree
  ;; v: view
  "v t" #'my/project-tree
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
  "x a ," #'my/align-comma
  ;; y/z: window buffer history
  "y" #'next-buffer
  "z" #'previous-buffer))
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
              #'my/md-toggle-view)
  (with-eval-after-load 'which-key
    (which-key-add-keymap-based-replacements romacs-markdown-mode-map
      "C-c v" '("Markdown View" . my/md-toggle-view))))

;; Transcript text has its own keymap. The composer keeps its send key.
(with-eval-after-load 'romacs-agent-log
  (keymap-set romacs-agent-log-mode-map "C-m" #'romacs-agent-log-composer)
  (keymap-set romacs-agent-log-transcript-map "C-m" #'romacs-agent-log-composer)
  (with-eval-after-load 'which-key
    (dolist (map (list romacs-agent-log-mode-map romacs-agent-log-transcript-map))
      (which-key-add-keymap-based-replacements map
        "C-m" '("Open Composer" . romacs-agent-log-composer)))))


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
  "Use M-o to open the target at point.
Open HTTP and HTTPS URLs in the system's default browser.
On Windows, open local directories in Explorer. Visit readable local
text and image files in Romacs.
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
         (url (when (stringp target) (ffap-url-p target)))
         (file (when (and (stringp target) (not url))
                 (expand-file-name
                  (if (and (eq system-type 'windows-nt)
                           (string-match-p "\\`/[[:alpha:]]:/" target))
                      (substring target 1)
                    target)
                  (if (derived-mode-p 'romacs-agent-log-mode)
                             (romacs-agent-log-links--base-dir)
                           default-directory)))))
    (cond ((and url (string-match-p "\\`https?://" target))
           (require 'browse-url)
           (if (and (eq system-type 'windows-nt)
                    (not (fboundp 'w32-shell-execute)))
               (start-process "romacs-browser" nil "rundll32.exe"
                              "url.dll,FileProtocolHandler"
                              (browse-url-encode-url target))
             (browse-url-default-browser target)))
          ((and file (eq system-type 'windows-nt)
                (not (file-remote-p file)) (file-directory-p file))
           (start-process "romacs-explorer" nil "explorer.exe"
                          (subst-char-in-string ?/ 92 (file-local-name file))))
          ((and file (my/local-file-p file))
           (find-file file))
          (t (call-interactively #'my/open-external)))))

(keymap-global-set "M-o" #'my/open-target)

;; Keep the Which-Key labels short enough to scan at each prefix.
(with-eval-after-load 'which-key
  (which-key-add-key-based-replacements
   "M-m" "Romacs"
   "M-m a" "Agent"
   "M-m a e" "Run Line"
   "M-m a h" "Handoff"
   "M-m a t" "Agent Tools"
   "M-m b" "Browse"
   "M-m y" "Next Buffer"
   "M-m z" "Previous Buffer"
   "M-m b p" "Open URL"
   "M-m b o" "Open Google"
   "M-m c" "Copy"
   "M-m c p" "Copy File Path"
   "M-m f" "Files"
   "M-m f f" "Find Home File"
   "M-m f e" "Romacs Setup"
   "M-m f e d" "Open Init"
   "M-m f e c" "Copy Code Block"
   "M-m f e R" "Reload Init"
   "M-m f e t" "Runtime Tree"
   "M-m i" "Insert"
   "M-m i t" "Timestamp"
   "M-m i r" "Update Revision"
   "M-m i s" "Insert Snippet"
   "M-m i S" "Snippets"
   "M-m i S n" "New Snippet"
   "M-m i e" "Emoticons"
   "M-m i e e" "Pick Emoticon"
   "M-m i e 1" "Happy"
   "M-m i e 2" "Blank Stare"
   "M-m i e 3" "Cry"
   "M-m i e 4" "Laugh"
   "M-m i e 5" "Shock"
   "M-m i e 6" "Middle Finger"
   "M-m i e 7" "Giggle"
   "M-m i e 8" "Smoke"
   "M-m i e 9" "Hit"
   "M-m i e 0" "Helpless"
   "M-m j" "Jump"
   "M-m j i" "Symbol Index"
   "M-m v" "View"
   "M-m v t" "Project Tree"
   "M-m w" "Windows"
   "M-m w f" "Follow Tail"
   "M-m w f e" "Follow Tail On"
   "M-m w f d" "Follow Tail Off"
   "M-m w [" "Widen Window"
   "M-m w ]" "Narrow Window"
   "M-m w {" "Taller Window"
   "M-m w }" "Shorter Window"
   "M-m x" "Text Editing"
   "M-m x s" "Select Block"
   "M-m x a" "Align"
   "M-m x a ;" "Align Semicolon"
   "M-m x a ," "Align Comma"
   "C-x C-a n" "Agent Worktree"
   "C-c <left>" "Previous Layout"
   "C-c <right>" "Next Layout"
   "C-b" "Fix Whitespace"
   "C-x 2" "Split Below"
   "C-x 3" "Split Right"
   "M-g TAB" "Quick Define"
   "M-g h" "Function Start"
   "M-g d" "Go to Define"
   "M-g f" "Go to Function"
   "M-o" "Open Target")
  (dotimes (index 9)
    (let ((number (1+ index)))
      (which-key-add-key-based-replacements
        (format "M-%d" number) (format "Window %d" number)))))

;; Start after the keymap is ready so the helper sees the final bindings.
(when (eq system-type 'windows-nt)
  (load (expand-file-name "romacs-english-keyboard.el"
                          (file-name-directory load-file-name)) nil t t)
  (romacs-english-keyboard-start))

;;; keys.el ends here
