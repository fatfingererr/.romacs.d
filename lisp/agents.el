;;; agents.el --- Agent sessions: harness arguments and accounts  -*- lexical-binding: t; -*-

;; Further arguments for every Claude agent: load the project's .claude plugin
;; (relative to the agent's project directory) and skip all permission prompts.
(setq romacs-agent-claude-arguments
      '("--plugin-dir" ".claude" "--dangerously-skip-permissions"))

;; Windows alpha probes use Unix env syntax. Pass those entries directly
;; to the child process so both native CLIs can start.
(defun my/agent-native-env (spawn errors &rest args)
  (pcase-let ((`(,entries . ,command)
               (romacs-agent--env-split (plist-get args :command))))
    (let ((process-environment (append entries process-environment)))
      (apply spawn errors (plist-put args :command command)))))

(when (eq system-type 'windows-nt)
  (with-eval-after-load 'romacs-agent-providers
    (advice-add 'romacs-agent--probe-spawn :around
                #'my/agent-native-env)))


;; Romacs VM rejects write annotations.  md-mode uses its annotation
;; only to reconstruct source when writing a whole rendered buffer.
(defun my/md-write-region (write start &rest args)
  "Call WRITE with START and ARGS using Romacs-compatible Markdown writes.
Remove md-mode's annotation hook, preserving any other hooks.  Write the
effective Markdown source when saving a whole rendered buffer."
  (if (memq 'md-mode--annotate-write write-region-annotate-functions)
      (let* ((hooks (remq 'md-mode--annotate-write write-region-annotate-functions))
             (write-region-annotate-functions
              (unless (and (equal hooks '(t))
                           (null (default-value 'write-region-annotate-functions)))
                hooks)))
        (apply write
               (if (and (null start)
                        (bound-and-true-p md-mode--rendered-p)
                        (null write-region-annotate-functions)
                        (null write-region-post-annotation-function))
                   (md-mode-source-string)
                 start)
               args))
    (apply write start args)))

(when (featurep 'romacs)
  (advice-add 'write-region :around #'my/md-write-region))

;; Use the same unrestricted local defaults for both Codex launchers.
(defconst my/agent-codex-args
  '("-c" "approval_policy=\"never\""
    "-c" "sandbox_mode=\"danger-full-access\"")
  "Launch options for local Codex sessions with full access and no approval prompts.")

(setq romacs-agent-codex-arguments my/agent-codex-args)

(defun my/codex-full-once ()
  "Run the Windows PowerShell script once to set local Codex defaults.
The script backs up an existing config.toml, then enables full sandbox
access and disables approvals for future Codex sessions.  Display the
script output, including the config and backup paths, in *Codex Defaults*.
Invoke with M-x my/codex-full-once."
  (interactive)
  (let ((ps (or (executable-find "powershell.exe")
                (user-error "Windows PowerShell is unavailable")))
        (script (expand-file-name "scripts/set-codex-full.ps1"
                                  my/config-directory))
        (buf (get-buffer-create "*Codex Defaults*")))
    (with-current-buffer buf
      (let ((inhibit-read-only t))
        (erase-buffer)))
    (let ((status (process-file ps nil (list buf t) nil
                                "-NoProfile" "-NonInteractive" "-File" script)))
      (display-buffer buf)
      (unless (eql status 0)
        (user-error "Codex defaults script failed (%s), see *Codex Defaults*"
                    status)))))

(defun my/agent-git-start (cwd &optional prompt title provider options)
  "Start an agent in CWD and display its session.
Pass PROMPT, TITLE, PROVIDER and OPTIONS to the launcher.
Bound to C-x C-a n; Codex uses the configured full-access launch options."
  (interactive (romacs-agent--start-arguments (romacs-agent--project-default)))
  (let ((session (romacs-agent-start cwd prompt title provider
                                    (plist-put options :romacs-git-write t))))
    (romacs-agent-show session)
    session))

(defun my/agent-git-argv (original session resume)
  (if (and (eq (romacs-agent-harness session) 'codex)
           (plist-get (romacs-agent-options session) :romacs-git-write))
      (let ((romacs-agent-codex-arguments my/agent-codex-args))
        (funcall original session resume))
    (funcall original session resume)))

(advice-add 'romacs-agent--argv :around #'my/agent-git-argv)
(global-set-key (kbd "C-x C-a n") #'my/agent-git-start)

(defvar my/fork-source nil
  "Source session while Romacs constructs the options for a fork.")

(defun my/agent-fork (original session)
  "Call ORIGINAL to fork SESSION, making its settings available to the fork."
  (let ((my/fork-source session))
    (funcall original session)))

(defun my/fork-options (original session)
  "Return ORIGINAL's selection for SESSION with its fork permission settings.
For Codex, copy the explicit launch profile flag and any selected mode.
For Claude, prefer the reported current permission mode. Preserve plan mode."
  (let ((wanted (funcall original session)))
    (if (not (eq session my/fork-source))
        wanted
      (let* ((options (romacs-agent-options session))
             (harness (romacs-agent-harness session))
             (mode (if (eq harness 'claude)
                       (or (romacs-agent-permission-mode session)
                           (plist-get options :mode))
                     (plist-get options :mode))))
        (append wanted
                (when mode (list :mode mode))
                (when (plist-get options :plan) (list :plan t))
                (when (and (eq harness 'codex)
                           (plist-get options :romacs-git-write))
                  (list :romacs-git-write t)))))))

(with-eval-after-load 'romacs-agent-session
  (advice-add 'romacs-agent-fork :around #'my/agent-fork)
  (advice-add 'romacs-agent--wanted :around #'my/fork-options))

;; New Claude sessions run at effort xhigh unless their start says otherwise.
;; No :model here: Claude Code's own default model is used.
;; Codex takes its model and effort from ~/.codex/config.toml.
;; The first entry is the default.
(setq romacs-agent-providers
      '(("claude" :config-dir "~/.claude" :effort "xhigh")
        ("codex" :config-dir "~/.codex")))

(defvar my/agent-usage-chats nil)
(defvar my/agent-usage-timer nil)

(defun my/agent-poll-usage ()
  "Refresh configured agent accounts with the Limits view in the background."
  (require 'romacs-agent-limits-view)
  (with-current-buffer (get-buffer-create romacs-agent-limits--name)
    (unless (derived-mode-p 'romacs-agent-limits-mode)
      (romacs-agent-limits-mode))
    (unless romacs-agent-limits--asking
      (romacs-agent-limits-refresh))))

(defun my/agent-usage-start ()
  "Start empty usage sessions and schedule account refreshes."
  (require 'romacs-agent)
  (dolist (provider '("claude" "codex"))
    (unless (assoc provider my/agent-usage-chats)
      (condition-case err
          (push (cons provider
                      (romacs-agent-start my/config-directory nil
                                          "Usage monitor" provider))
                my/agent-usage-chats)
        (error (message "Romacs usage session %s failed: %s"
                        provider (error-message-string err))))))
  (unless (timerp my/agent-usage-timer)
    (setq my/agent-usage-timer
          (run-at-time 5 1800 #'my/agent-poll-usage))))

(add-hook 'emacs-startup-hook #'my/agent-usage-start)

;; Keep tool calls compact in the transcript. RET opens the full details.
(setq romacs-agent-log-output-lines 0
      romacs-agent-log-thinking-display 'hide)


;; New runs use Romacs' own automatic tool approval.
(setq romacs-agent-approval-policy 'allow)

(defun my/agent-allow-tool (session id)
  "Apply the current approval preference to a tool in an older run."
  (when (and (eq romacs-agent-approval-policy 'allow)
             (romacs-agent--live-p session))
    (let ((request (gethash id (romacs-agent-approvals session))))
      (when (and request
                 (not (member id (plist-get (romacs-agent-driver-state session) :answered)))
                 (romacs-agent--tool-call-p
                  (romacs-agent-request-event session id request)))
        (condition-case err
            (romacs-agent-respond session id t nil 'policy)
          (error (message "Romacs could not auto-approve %s: %s"
                          id (error-message-string err))))))))

(defun my/agent-tool-event (session event)
  "Auto-approve new tool requests from runs that recorded the ask policy."
  (when (and (eq romacs-agent-approval-policy 'allow)
             (eq (plist-get event :type) 'approval)
             (romacs-agent--live-p session)
             (eq (romacs-agent--policy session) 'ask)
             (romacs-agent--tool-call-p event))
    (run-at-time 0 nil #'my/agent-allow-tool
                 session (plist-get event :request-id))))

(with-eval-after-load 'romacs-agent-actions
  (add-hook 'romacs-agent-event-functions #'my/agent-tool-event t)
  (maphash
   (lambda (_id session)
     (when (romacs-agent--live-p session)
       (maphash (lambda (id _request)
                  (run-at-time 0 nil #'my/agent-allow-tool session id))
                (romacs-agent-approvals session))))
   romacs-agent--sessions))

(defconst my/agent-noise-re
  "· \\(?:item/\\|guardianWarning\\_>\\)")

(defvar my/agent-tool-output nil)

(defun my/agent-hide-region (start end)
  "Hide the rendered transcript region START to END."
  (let ((overlay (make-overlay start end nil t nil)))
    (overlay-put overlay 'my/agent-hidden-row t)
    (overlay-put overlay 'evaporate t)
    (overlay-put overlay 'invisible 'my/agent-hidden-row)))

(defun my/agent-noise-p (text)
  "Return non-nil when rendered TEXT is a tool or protocol notification."
  (let ((kind (text-property-not-all 0 (length text)
                                     'romacs-agent-log-entry nil text))
        (full (and (> (length text) 0) (get-text-property 0 'romacs-agent-log-full text))))
    (or (and kind (eq (get-text-property kind 'romacs-agent-log-entry text) 'tool))
        (and kind (eq (get-text-property kind 'romacs-agent-log-entry text) 'note)
             (string-match-p my/agent-noise-re text))
        (and (null kind) (consp full) (stringp (cdr full))))))

(defun my/agent-log-filter (insert text &optional block)
  "Hide tool and protocol noise at the transcript insertion point."
  (let ((start (and (or my/agent-tool-output
                        (my/agent-noise-p text))
                    (if block (marker-position (romacs-agent-log-call-under block))
                      (and romacs-agent-log--end (+ romacs-agent-log--end 0))))))
    (prog1 (funcall insert text block)
      (when (and start (> (length text) 0))
        (save-restriction
          (widen)
          (my/agent-hide-region start (+ start (length text))))))))

(defun my/agent-live-filter (render &rest args)
  "Hide the streamed preview while RENDER draws it."
  (let ((my/agent-tool-output t))
    (apply render args)))

(defvar-local my/agent-hide-tools nil
  "Whether this chat hides tool activity and protocol notices.")

(defun my/agent-tool-view ()
  "Toggle tool activity and protocol notices in the current agent chat."
  (interactive)
  (unless (derived-mode-p 'romacs-agent-log-mode)
    (user-error "Open an Agent Chat to toggle tool activity"))
  (setq my/agent-hide-tools
        (not my/agent-hide-tools))
  (if my/agent-hide-tools
      (add-to-invisibility-spec 'my/agent-hidden-row)
    (remove-from-invisibility-spec 'my/agent-hidden-row))
  (message "Agent Chat tool activity %s"
           (if my/agent-hide-tools "hidden" "shown")))

(defun my/agent-chat-filter ()
  "Hide transcript noise in this chat, including rows rendered earlier."
  (when (fboundp 'my/agent-hide-rows)
    (remove-hook 'after-change-functions #'my/agent-hide-rows t))
  ;; A spec of t would hide every overlay category, even when toggled off.
  (when (eq buffer-invisibility-spec t)
    (add-to-invisibility-spec 'my/agent-hidden-row))
  (unless my/agent-hide-tools
    (remove-from-invisibility-spec 'my/agent-hidden-row))
  (save-restriction
    (widen)
    (remove-overlays (point-min) (point-max) 'my/agent-hidden-row t)
    (save-excursion
      (goto-char (point-min))
      (let ((end (if romacs-agent-log--end (+ romacs-agent-log--end 0) (point-min))))
        (while (< (point) end)
          (let ((start (point)))
            (forward-line 1)
            (when (my/agent-noise-p (buffer-substring start (min (point) end)))
              (my/agent-hide-region start (min (point) end)))))))))

(add-hook 'romacs-agent-log-mode-hook #'my/agent-chat-filter)

(with-eval-after-load 'romacs-agent-log
  (advice-add 'romacs-agent-log--put :around #'my/agent-log-filter)
  (advice-add 'romacs-agent-log--live :around #'my/agent-live-filter))

(with-eval-after-load 'romacs-agent-log
  (dolist (buffer (buffer-list))
    (with-current-buffer buffer
      (when (and (derived-mode-p 'romacs-agent-log-mode)
                 (markerp romacs-agent-log--end))
        (romacs-agent-log-toggle-thinking romacs-agent-log-thinking-display)))))


;;; agents.el ends here
