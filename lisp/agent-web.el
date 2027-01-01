;;; agent-web.el --- Optional local Web backend  -*- lexical-binding: t; -*-

(require 'goto-addr)

;; The configuration and extension use different Git object formats. Install
;; https://github.com/fatfingererr/romacs-agent-web.git as a separate checkout
;; in extensions/romacs-agent-web at 9b041abeb4f820f05ef1ae1cb6b3c3e753252b50.
;; Reuse matching persistent routes. New routes follow the editor process.

(defvar my/web-auto t
  "When non-nil, start the Web backend after interactive Windows startup.")
(defvar my/web-process nil "Web process belonging to this editor.")
(defvar my/web-cli nil "Pending Tailscale Serve command, if any.")
(defvar my/web-instance nil "Zero-based agent store index, fixed for this editor.")
(defvar my/web-slot 0 "Zero-based port pair selected for the current Web process.")
(defconst my/web-limit 32 "Number of consecutive port pairs reserved for selection.")
(defvar my/web-proxy nil "Foreground Serve process owned by this editor.")
(defvar my/web-timer nil "Pending Web startup timer, or nil.")
(defvar my/web-owner nil "Listener list created by Web startup, or nil.")
(defconst my/web-log "*Romacs Web*"
  "Background buffer for Web diagnostics and the pairing code.")

(defun my/web-root (root)
  "Return the sibling of agent ROOT reserved for this secondary editor."
  (format "%s-%d/" (directory-file-name root) (1+ my/web-instance)))

(defun my/web-claim ()
  "Claim a stable agent store before any session loads, keeping the default first.
Keep runtime sockets separate too, without changing XDG paths for other programs."
  (unless my/web-instance
    (require 'romacs-agent-core)
    (let ((root (romacs-agent--state-root)) (index 0))
      (while (and (< index my/web-limit)
                  (not (romacs--agent-owner-lock
                        (if (zerop index) root
                          (let ((my/web-instance index)) (my/web-root root)))
                        'acquire)))
        (setq index (1+ index)))
      (when (= index my/web-limit) (error "All Web agent stores are busy"))
      (setq my/web-instance index)
      (unless (zerop index)
        (advice-add 'romacs-agent--state-root :filter-return #'my/web-root)
        (advice-add 'romacs-agent--runtime-root :filter-return #'my/web-root)))))

(defun my/web-local ()
  "Return the loopback HTTP port for the selected pair."
  (+ 17582 my/web-slot))

(defun my/web-https ()
  "Return the tailnet HTTPS port for the selected pair."
  (+ 8443 my/web-slot))

(defun my/web-target ()
  "Return the local proxy destination for this editor."
  (format "http://127.0.0.1:%d" (my/web-local)))

(defun my/web-python ()
  "Return the launcher's Python when installed, or a Python on PATH."
  (let* ((local (getenv "LOCALAPPDATA"))
         (venv (and local (expand-file-name "romacs-agent-web/venv/Scripts/python.exe" local)))
         (python (executable-find "python")))
    (cond ((and venv (file-executable-p venv)) venv)
          ((and python (not (string-match-p "/WindowsApps/" python))) python)
          (t (error "Install Python and run start-windows.cmd --check")))))

(defface my/web-code
  '((((class color) (background dark)) :foreground "#ffd580" :weight bold)
    (((class color) (background light)) :foreground "#934100" :weight bold)
    (t :weight bold :underline t))
  "Emphasize the single-use code separately from connection status.")

(defconst my/web-keywords
  '(("^Pairing code (5 minutes): *\\([0-9]\\{8\\}\\)"
     (0 'font-lock-keyword-face) (1 'my/web-code t))
    ("^Serve ready:" . 'success)
    ("^Romacs #[0-9]+" . 'bold)
    ("\\_<\\(localhost\\|tailnet HTTPS\\) \\([0-9]+\\)"
     (1 'shadow) (2 'font-lock-constant-face))
    ("^.*\\_<\\(failed\\|error\\|unavailable\\|cannot\\|missing\\)\\_>.*$" . 'error)
    ("^\\(Web\\|Serve\\) stopped:.*" . 'warning))
  "Font Lock rules for service output. Never highlight unrelated digits as codes.")

(define-derived-mode my/web-mode special-mode "Romacs Web"
  "Follow Web output. Open URLs with RET or a click, and close the view with q.
Press R to restart Web with a new pairing code, revoking the previous pairing."
  (buffer-disable-undo)
  (setq-local truncate-lines t)
  (setq-local font-lock-defaults '(my/web-keywords t t))
  (setq-local header-line-format
              '("  " (:propertize "R" face my/web-code) "  New pairing code"
                (:propertize " (disconnects phone)" face shadow)
                "     " (:propertize "RET" face bold) "  Open link"
                "     " (:propertize "q" face bold) "  Close view"))
  (setq-local goto-address-url-face 'link)
  ;; URL overlays take precedence over the major mode's keyboard bindings.
  (setq-local goto-address-highlight-keymap (copy-keymap goto-address-highlight-keymap))
  (define-key goto-address-highlight-keymap (kbd "RET") #'browse-url-at-point)
  (goto-address-mode 1))

(define-key my/web-mode-map (kbd "R") #'my/web-renew)

(defconst my/web-noise
  (concat "^\\(?:Check 'tailscale serve status'.*\\|tailscale serve --bg .*"
          "\\|https://[^ \r\n]+/ via 127\\.0\\.0\\.1:[0-9]+\\|Serve enabled: .*"
          "\\|Available within your tailnet:.*\\|https://[^ \r\n]+/\\||-- proxy .*"
          "\\|Press Ctrl+C to exit\\.\\)\\r?\n"
          "\\|   Ctrl\\+C to revoke and stop\\r?$")
  "Launcher instructions superseded by the managed Serve URL and editor commands.")

(defun my/web-style (start end)
  "Style output between START and END, including a previously partial line.
Keep the original text available to the backend and proxy readiness checks."
  (save-excursion
    (goto-char start)
    (beginning-of-line)
    (let ((beg (point)))
      (with-silent-modifications
        (while (re-search-forward my/web-noise end t)
          (add-text-properties (match-beginning 0) (match-end 0)
                               '(invisible t rear-nonsticky t))))
      (when (< beg end)
        (font-lock-flush beg end)
        (font-lock-ensure beg end)))))

(defun my/web-buffer ()
  "Return the read-only Web console without displaying it."
  (with-current-buffer (get-buffer-create my/web-log)
    (unless (derived-mode-p 'my/web-mode)
      (my/web-mode)
      (my/web-style (point-min) (point-max)))
    (current-buffer)))

(defun my/web-stream (proc chunk)
  "Insert CHUNK at PROC's marker and style only the affected lines."
  (when (buffer-live-p (process-buffer proc))
    (with-current-buffer (process-buffer proc)
      (let ((start (marker-position (process-mark proc)))
            (inhibit-read-only t))
        (internal-default-process-filter proc chunk)
        (my/web-style start (marker-position (process-mark proc)))))))

(defun my/web-note (text)
  "Append TEXT to the Web output buffer without opening a window."
  (with-current-buffer (my/web-buffer)
    (let ((inhibit-read-only t) (start (point-max)))
      (save-excursion
        (goto-char start)
        (insert text "\n")
        (my/web-style start (point))))))

(defun my/web-clear-qr ()
  "Remove the inactive route's text QR code without erasing log messages."
  (when (get-buffer my/web-log)
    (with-current-buffer my/web-log
      (let ((start (text-property-not-all (point-min) (point-max) 'my/web-qr nil))
            (inhibit-read-only t))
        (when start
          (delete-region start (next-single-property-change start 'my/web-qr nil (point-max))))))))

(defun my/web-ready (host)
  "Show the confirmed HTTPS address for HOST and its text QR code in the log.
Encode only the URL. The single-use pairing code stays on the computer."
  (let* ((url (format "https://%s/" host))
         (line (concat "Serve ready: " url "\n"))
         (inhibit-read-only t))
    (with-current-buffer (my/web-buffer)
      (unless (text-property-any (point-min) (point-max) 'my/web-qr t)
        (save-excursion
          (goto-char (point-max))
          (unless (looking-back (regexp-quote line) (max (point-min) (- (point) (length line))))
            (my/web-note (string-trim-right line)))
          (goto-char (point-max))
          (condition-case err
              (progn
                (require 'qrencode)
                (insert (propertize (qrencode url) 'font-lock-face 'qrencode-face
                                    'my/web-qr t 'rear-nonsticky t)))
            (error (my/web-note (format "QR unavailable: %s" (error-message-string err))))))))))

(defun my/web-route (text host)
  "Classify Serve status JSON TEXT for HOST as free, ready or occupied."
  (let* ((config (json-parse-string text))
         (tcp (gethash "TCP" config))
         (foreground (gethash "Foreground" config))
         (web (gethash "Web" config))
         (funnel (gethash "AllowFunnel" config))
         (key (number-to-string (my/web-https)))
         (suffix (concat ":" key))
         (port (and tcp (gethash key tcp)))
         (site (and web (gethash host web)))
         (paths (and site (gethash "Handlers" site)))
         (root (and paths (gethash "/" paths))))
    (cond
     ((and foreground
           (seq-some (lambda (entry)
                       (let ((ports (gethash "TCP" entry)))
                         (and ports (gethash key ports))))
                     (hash-table-values foreground))) 'occupied)
     ((and funnel (seq-some (lambda (name)
                              (and (string-suffix-p suffix name) (eq t (gethash name funnel))))
                            (hash-table-keys funnel))) 'occupied)
     ((and port (eq t (gethash "HTTPS" port))
           root (equal (my/web-target) (gethash "Proxy" root))) 'ready)
     ((or port (and web (seq-some (lambda (name) (string-suffix-p suffix name))
                                  (hash-table-keys web)))) 'occupied)
     (t 'free))))

(defun my/web-command (args done)
  "Run Tailscale Serve with ARGS asynchronously and pass success output to DONE.
Ignore stale results after a Web restart and log failures in the Web buffer."
  (let ((backend my/web-process)
        (default-directory my/config-directory)
        (output ""))
    (setq my/web-cli
          (make-process
           :name "romacs-web-serve" :noquery t :connection-type 'pipe
           :command (append '("tailscale" "serve") args)
           :filter (lambda (_ chunk) (setq output (concat output chunk)))
           :sentinel
           (lambda (proc event)
             (when (and (eq proc my/web-cli) (not (process-live-p proc)))
               (setq my/web-cli nil)
               (when (and (eq backend my/web-process) (process-live-p backend))
                 (condition-case err
                     (if (and (eq (process-status proc) 'exit)
                              (zerop (process-exit-status proc)))
                         (funcall done output)
                       (my/web-note (concat "Serve failed: " event output)))
                   (error (my/web-note (error-message-string err)))))))))
    (process-send-eof my/web-cli)))

(defun my/web-unserve ()
  "Stop only the temporary Serve route created by this editor."
  (my/web-clear-qr)
  (let ((proxy my/web-proxy))
    (setq my/web-proxy nil)
    (when (and proxy (process-live-p proxy)) (delete-process proxy))))

(defun my/web-proxy-exit (proc event)
  "Handle EVENT for Serve PROC, retrying concurrent configuration writes."
  (when (and (eq proc my/web-proxy) (not (process-live-p proc)))
    (setq my/web-proxy nil)
    (my/web-clear-qr)
    (let* ((backend my/web-process)
           (tries (or (and backend (process-get backend 'web-retries)) 0)))
      (if (and backend (< tries 4) (buffer-live-p (process-buffer proc))
               (with-current-buffer (process-buffer proc)
                 (save-excursion
                   (goto-char (point-max))
                   (re-search-backward "etag mismatch\\|Another client is changing"
                                       (process-get proc 'web-begin) t))))
          (progn
            (process-put backend 'web-retries (1+ tries))
            (run-at-time (+ 0.25 (/ (random 750) 1000.0)) nil
                         (lambda () (when (eq backend my/web-process) (my/web-serve)))))
        (my/web-note (concat "Serve stopped: " event))))))

(defun my/web-proxy-log (proc chunk)
  "Append CHUNK from PROC and wait for Serve to report the expected proxy."
  (my/web-stream proc chunk)
  (when (and (eq proc my/web-proxy) (buffer-live-p (process-buffer proc))
             my/web-process (process-live-p my/web-process))
    (with-current-buffer (process-buffer proc)
      (save-excursion
        (goto-char (process-get proc 'web-begin))
        (let ((host (process-get my/web-process 'web-host)))
          (when (and host (search-forward (format "https://%s/" host) nil t)
                     (re-search-forward (concat "proxy " (regexp-quote (my/web-target)) "\r?\n") nil t))
            (set-process-filter proc #'my/web-stream)
            (my/web-ready host)))))))

(defun my/web-publish ()
  "Attach an ephemeral tailnet HTTPS route to the running backend."
  (let ((default-directory my/config-directory)
        (begin (with-current-buffer (get-buffer-create my/web-log) (point-max))))
    (setq my/web-proxy
          (make-process
           :name "romacs-web-proxy" :buffer (get-buffer-create my/web-log)
           :command (list "tailscale" "serve" (format "--https=%d" (my/web-https))
                          (my/web-target))
           :connection-type 'pipe :noquery t
           :filter #'my/web-proxy-log :sentinel #'my/web-proxy-exit))
    (process-put my/web-proxy 'web-begin begin)))

(defun my/web-next ()
  "Retry with the next port pair while keeping this editor's store and sockets."
  (let ((old my/web-process))
    (setq my/web-process nil)
    (when (and old (process-live-p old)) (delete-process old)))
  (my/web-unserve)
  (setq my/web-slot (1+ my/web-slot))
  (my/web-try))

(defun my/web-serve ()
  "Ensure tailnet HTTPS for the running Web backend without replacing routes.
Reuse an existing mapping or hold a new one until Web stops."
  (interactive)
  (unless (or my/web-cli my/web-proxy)
    (condition-case err
        (let ((host (and my/web-process (process-live-p my/web-process)
                         (process-get my/web-process 'web-host))))
          (unless host (error "Web backend is not ready"))
          (my/web-command
           '("status" "--json")
           (lambda (text)
             (pcase (my/web-route text host)
               ('free (my/web-publish))
               ('ready (my/web-ready host))
               ('occupied (my/web-next))))))
      (error (my/web-note (error-message-string err))))))

(defun my/web-output (proc chunk)
  "Append CHUNK from PROC and configure Serve once the backend reports its bound URL."
  (my/web-stream proc chunk)
  (when (and (eq proc my/web-process) (buffer-live-p (process-buffer proc)))
    (with-current-buffer (process-buffer proc)
      (save-excursion
        (goto-char (point-min))
        (when (re-search-forward
               (format "^https://\\([^ /\n]+:%d\\)/ via 127\\.0\\.0\\.1:%d"
                       (my/web-https) (my/web-local)) nil t)
          (process-put proc 'web-host (match-string-no-properties 1))
          (set-process-filter proc #'my/web-stream)
          (my/web-serve))))))

(defun my/web-release ()
  "Release only listeners started here, leaving other clients connected."
  (when (and my/web-owner
             (eq my/web-owner (bound-and-true-p romacs-agent-service--listeners))
             (not (bound-and-true-p romacs-agent-service--peers)))
    (ignore-errors (romacs-agent-service-stop)))
  (setq my/web-owner nil))

(defun my/web-exit (process event)
  "Record EVENT when the current Web PROCESS exits and release unused listeners."
  (when (and (eq process my/web-process) (not (process-live-p process)))
    (setq my/web-process nil)
    (my/web-unserve)
    (if (and (buffer-live-p (process-buffer process))
             (with-current-buffer (process-buffer process)
               (save-excursion
                 (goto-char (point-min))
                 (search-forward (format "Cannot bind 127.0.0.1:%d." (my/web-local)) nil t))))
        (my/web-next)
      (my/web-release)
      (my/web-note (concat "Web stopped: " event)))))

(defun my/web-launch ()
  "Start the local Python backend against this editor's relay socket."
  (let* ((default-directory (expand-file-name "extensions/romacs-agent-web/" my/config-directory))
         (script (expand-file-name "server.py" default-directory))
         (python (my/web-python)))
    (unless (file-readable-p script)
      (error "Web extension missing: %s (see lisp/agent-web.el)" script))
    (require 'romacs-agent-service)
    (unless (bound-and-true-p romacs-agent-service--listeners)
      (romacs-agent-service-start)
      (setq my/web-owner romacs-agent-service--listeners))
    (let ((socket (seq-find (lambda (name) (equal "service-relay.sock" (file-name-nondirectory name)))
                            (mapcar #'cadr romacs-agent-service--listeners))))
      (unless socket (error "Agent relay listener unavailable"))
      (setq my/web-process
            (make-process :name "romacs-agent-web" :buffer (get-buffer-create my/web-log)
                          :command (list python "-E" "-s" "-B" "-u" script "--service" socket
                                         "--port" (number-to-string (my/web-local))
                                         "--https-port" (number-to-string (my/web-https)))
                          :connection-type 'pipe :noquery t :coding 'utf-8
                          :filter #'my/web-output :sentinel #'my/web-exit)))))

(defun my/web-try ()
  "Try one port pair, discarding pairing codes from unsuccessful attempts."
  (condition-case err
      (progn
        (with-current-buffer (my/web-buffer)
          (let ((inhibit-read-only t)) (erase-buffer)))
        (when (>= my/web-slot my/web-limit) (error "No Web port pair available"))
        (my/web-note (format "Romacs #%d   localhost %d   tailnet HTTPS %d"
                             (1+ my/web-instance) (my/web-local) (my/web-https)))
        (my/web-launch))
    (error
     (my/web-release)
     (my/web-note (error-message-string err)))))

(defun my/web-start ()
  "Start Web asynchronously once. Use M-x my/web-status to inspect the result."
  (interactive)
  (if (and my/web-process (process-live-p my/web-process))
      (my/web-serve)
    (condition-case err
        (progn (my/web-claim) (setq my/web-slot my/web-instance) (my/web-try))
      (error (my/web-note (error-message-string err))))))

(defun my/web-stop ()
  "Cancel pending Web startup and stop only this editor's Web child."
  (interactive)
  (when my/web-timer (cancel-timer my/web-timer))
  (setq my/web-timer nil)
  (when (and my/web-cli (process-live-p my/web-cli))
    (delete-process my/web-cli))
  (setq my/web-cli nil)
  (my/web-unserve)
  (let ((backend my/web-process))
    (setq my/web-process nil)
    (when (and backend (process-live-p backend)) (delete-process backend)))
  (my/web-release))

(defun my/web-renew ()
  "Restart this editor's Web backend to issue a fresh single-use pairing code.
R in the Web console disconnects the paired browser and invalidates its session."
  (interactive)
  (my/web-stop)
  (my/web-start))

(defun my/web-status ()
  "Show the local Web console, including any pairing code or startup error."
  (interactive)
  (unless (get-buffer my/web-log) (my/web-note "Web has not started."))
  (pop-to-buffer (my/web-buffer)))

(defun my/web-schedule ()
  "Defer Web startup until the editor can process timers, without retrying failures."
  (when (and my/web-auto (not noninteractive) (eq system-type 'windows-nt)
             (not my/web-timer) (not (and my/web-process (process-live-p my/web-process))))
    (unless (get-buffer my/web-log)
      (my/web-note "Waiting for Web startup."))
    (setq my/web-timer
          (run-at-time 2 nil (lambda ()
                               (setq my/web-timer nil)
                               (when my/web-auto (my/web-start)))))))

(when (and my/web-auto (not noninteractive) (eq system-type 'windows-nt))
  (my/web-claim))
(add-hook 'emacs-startup-hook #'my/web-schedule)
(add-hook 'kill-emacs-hook #'my/web-stop)

;;; agent-web.el ends here
