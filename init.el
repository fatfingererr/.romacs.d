;;; init.el --- Personal Romacs configuration  -*- lexical-binding: t; -*-

;; Romacs reads ~/.config/romacs/init.el, which loads this file: install.ps1
;; adds that line.  Each concern is a module in lisp/, as the Spacemacs layer
;; kept them; keys.el holds every personal key.
;;
;; lisp/ is loaded file by file and kept off the load-path: its names (org.el,
;; files.el, window.el) are GNU libraries' too, and on the load-path they would
;; shadow them, so (require 'org) would load the wrong file.

(defconst fatfingererr/config-directory
  (file-name-directory (or load-file-name buffer-file-name))
  "This repository's directory: init.el's, and lisp/'s and snippets/' parent.")

;; Portable Windows tools also need to be visible to shell commands.
(when (eq system-type 'windows-nt)
  (let* ((paths (split-string (or (getenv "PATH") "") path-separator t))
         (dictionaries (expand-file-name "bin/hunspell/dictionaries"
                                          fatfingererr/config-directory)))
    (dolist (relative '("bin" "bin/hunspell" "bin/etags" "bin/clangd/bin"))
      (let ((directory (expand-file-name relative fatfingererr/config-directory)))
        (when (file-directory-p directory)
          (add-to-list 'exec-path directory)
          (setf paths (cons (convert-standard-filename directory)
                           (delete (convert-standard-filename directory) paths))))))
    (setenv "PATH" (mapconcat #'identity paths path-separator))
    (when (file-directory-p dictionaries)
      (let ((paths (split-string (or (getenv "DICPATH") "") path-separator t)))
        (let ((dictionary-path (convert-standard-filename dictionaries)))
          (setq paths (cons dictionary-path (delete dictionary-path paths))))
        (setenv "DICPATH" (mapconcat #'identity paths path-separator))))))


(defconst fatfingererr/modules
  '("defaults"     ; auto-save, file types, shells
    "ui"           ; font size, moving between windows
    "recovery"     ; crash checkpoint instructions
    "agents"       ; agent harness arguments and accounts
    "ai-usage"     ; automatic Codex and Claude token ledger
    "agent-context" ; live Lisp queries for Romacs agents
    "agent-elisp"   ; source trees, bindings and references
    "agent-runtime" ; reusable local reports and invocation counts
    "agent-plan"    ; small, versioned handoffs between agents
    "agent-logic"   ; optional evidence-backed skill contracts
    "agent-logic-view" ; task inspector and release example
    "agent-runtime-work" ; caller attribution for AI skill operations
    "agent-project" ; versioned Git summaries and bounded file indexes
    "agent-runtime-tree" ; live Tractatus runtime browser
    "packages"     ; third-party packages: use-package, installed from Git
    "weather"      ; wttrin weather forecasts
    "wakatime"     ; WakaTime coding time
    "snippets"     ; yasnippet, with the snippets in snippets/
    "org"          ; Org editing, Babel, HTML export
    "editing"      ; timestamps, revision lines, alignment
    "emoticon"     ; emoticons by name and number
    "files"        ; finding files from home, opening Google
    "window"       ; splitting and selecting the new window
    "follow-tail"  ; keeping a buffer's windows at its end
    "memo"         ; memo.org, opened at startup
    "jump"         ; C++ Class::name jumps
    "command-history"
    "keys")        ; every personal key, last: it binds the commands above
  "The modules in lisp/, in the order they load.")

(let ((dir (expand-file-name "lisp" fatfingererr/config-directory)))
  (dolist (module fatfingererr/modules)
    (load (expand-file-name (concat module ".el") dir) nil t t)))

(fatfingererr/ai-usage-mode 1)

(defun fatfingererr/agent-title-with-harness (title harness)
  "Prefix TITLE with the name of the Codex or Claude HARNESS."
  (let ((name (format "%s" harness)))
    (if (member name '("codex" "claude"))
        (concat "[" name "] "
                (replace-regexp-in-string
                 "\\`\\(?:\\[\\(?:codex\\|claude\\)\\][ \t]*\\)+" "" title))
      title)))

(defun fatfingererr/agent-buffer-name-with-harness (original session)
  "Add SESSION's harness prefix to the buffer name from ORIGINAL."
  (let ((name (funcall original session)))
    (save-match-data
      (if (string-match "\\`\\*\\(?:sub\\)?agent: " name)
          (let ((start (match-end 0)))
            (concat (substring name 0 start)
                    (fatfingererr/agent-title-with-harness
                     (substring name start -1) (romacs-agent-harness session))
                    "*"))
        name))))

(with-eval-after-load 'romacs-agent-log-source
  (advice-add 'romacs-agent-log--buffer-name :around
              #'fatfingererr/agent-buffer-name-with-harness))

(defun fatfingererr/agent-chat-rename ()
  "Rename the current agent chat and prefix the title by harness."
  (interactive)
  (let* ((session (romacs-agent-menu--session))
         (harness (romacs-agent-harness session))
         (title (read-string "Title: "
                             (fatfingererr/agent-title-with-harness
                              (romacs-agent-title session) harness))))
    (romacs-agent-chat-rename
     (fatfingererr/agent-title-with-harness title harness))))

(with-eval-after-load 'romacs-agent-menu
  (keymap-set romacs-agent-log-mode-map "C-c s" #'romacs-agent-chat-settle)
  (keymap-set romacs-agent-log-mode-map "C-c r" #'romacs-agent-chat-resume)
  (keymap-set romacs-agent-log-mode-map "C-c f" #'romacs-agent-chat-fork)
  (keymap-set romacs-agent-log-mode-map "C-c C-r" #'fatfingererr/agent-chat-rename))

(when (eq system-type 'windows-nt)
  (let ((library (expand-file-name "symon.el" (file-name-directory load-file-name))))
    (when (file-readable-p library)
      (autoload 'symon-mode library "Toggle the system monitor." t)
      (setq symon-refresh-rate 1)
      (add-hook 'emacs-startup-hook (lambda () (symon-mode 1))))))

(defvar-local fatfingererr/system-monitor-timer nil)

(defun fatfingererr/system-monitor-refresh (buffer)
  (when (get-buffer-window buffer t)
    (with-current-buffer buffer
      (let ((inhibit-read-only t))
        (save-excursion
          (erase-buffer)
          (insert "System Monitor\n\n")
          (if symon-mode
              (dolist (monitor '((symon-windows-cpu-monitor . "CPU")
                                 (symon-windows-memory-monitor . "Memory")
                                 (symon-windows-network-rx-monitor . "Network receive")
                                 (symon-windows-network-tx-monitor . "Network send")))
                (let* ((render (aref (get (car monitor) 'symon-monitor) 2))
                       (reading (funcall render)))
                  (insert (format "%-18s " (cdr monitor))
                          (substring reading (1+ (string-match ":" reading)))
                          "\n\n")))
            (insert "System monitor is paused. Run M-x symon-mode to resume.\n")))))))

(defun fatfingererr/system-monitor ()
  "Show live CPU, memory, and network readings in a dedicated buffer."
  (interactive)
  (unless (bound-and-true-p symon-mode)
    (symon-mode 1))
  (let ((buffer (get-buffer-create "*System Monitor*")))
    (pop-to-buffer buffer)
    (unless (timerp fatfingererr/system-monitor-timer)
      (special-mode)
      (setq fatfingererr/system-monitor-timer
            (run-with-timer 1 1 #'fatfingererr/system-monitor-refresh buffer))
      (add-hook 'kill-buffer-hook
                (lambda () (cancel-timer fatfingererr/system-monitor-timer))
                nil t))
    (fatfingererr/system-monitor-refresh buffer)))

;;; init.el ends here
