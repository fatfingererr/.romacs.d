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
  "a e" #'fatfingererr/agent-execute-line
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
  "w [" #'fatfingererr/window-widen
  "w ]" #'fatfingererr/window-narrow
  "w {" #'fatfingererr/window-heighten
  "w }" #'fatfingererr/window-shorten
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
                         (fatfingererr/select-numbered-window
                          window-number current-prefix-arg)))))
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


(defun fatfingererr/agent-command-finish ()
  "Make the finished agent terminal read-only and let q close its window."
  (read-only-mode 1)
  (use-local-map (copy-keymap (current-local-map)))
  (local-set-key (kbd "q") #'quit-window))

(defun fatfingererr/agent-execute-line ()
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
            (fatfingererr/agent-command-finish)
          (add-hook 'romacs-term-exit-hook #'fatfingererr/agent-command-finish nil t))))))

(defun fatfingererr/openable-local-file-p (file)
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

(defun fatfingererr/open-target ()
  "Visit an accessible local file at point, or open the target externally."
  (interactive)
  (require 'ffap)
  (let* ((link (cond ((derived-mode-p 'romacs-agent-log-mode)
                      (romacs-agent-log-links--target-at (point)))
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
    (if (and file (fatfingererr/openable-local-file-p file))
        (find-file file)
      (call-interactively #'fatfingererr/open-target-externally))))

(keymap-global-set "M-o" #'fatfingererr/open-target)

;;; keys.el ends here
