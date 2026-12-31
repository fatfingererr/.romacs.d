;;; agents.el --- Agent sessions: harness arguments and accounts  -*- lexical-binding: t; -*-

;; Further arguments for every Claude agent: load the project's .claude plugin
;; (relative to the agent's project directory) and skip all permission prompts.
(setq romacs-agent-claude-arguments
      '("--plugin-dir" ".claude" "--dangerously-skip-permissions"))

;; Windows alpha probes use Unix env syntax. Pass those entries directly
;; to the child process so both native CLIs can start.
(defun fatfingererr/agent-probe-native-env (spawn errors &rest args)
  (pcase-let ((`(,entries . ,command)
               (romacs-agent--env-split (plist-get args :command))))
    (let ((process-environment (append entries process-environment)))
      (apply spawn errors (plist-put args :command command)))))

(when (eq system-type 'windows-nt)
  (with-eval-after-load 'romacs-agent-providers
    (advice-add 'romacs-agent--probe-spawn :around
                #'fatfingererr/agent-probe-native-env)))


;; Keep workspace sandboxing and allow requests for protected paths such as .git.
(setq romacs-agent-codex-arguments
      '("-c" "approval_policy=\"on-request\"" "-c" "sandbox_mode=\"workspace-write\""))

;; The romacs-git profile is defined in ~/.codex/config.toml.  Codex stores
;; the profile name in each thread and reloads it on resume.  Romacs does not
;; keep :romacs-git-write across restarts, so the definition must stay there.
(defconst fatfingererr/agent-codex-git-arguments
  '("-c" "approval_policy=\"on-request\""
    "-c" "default_permissions=\"romacs-git\""))

(defun fatfingererr/agent-start-with-git (cwd &optional prompt title provider options)
  "Start an agent using the configured workspace profile for Codex."
  (interactive (romacs-agent--start-arguments (romacs-agent--project-default)))
  (let ((session (romacs-agent-start cwd prompt title provider
                                    (plist-put options :romacs-git-write t))))
    (romacs-agent-show session)
    session))

(defun fatfingererr/agent-git-argv (original session resume)
  (if (and (eq (romacs-agent-harness session) 'codex)
           (plist-get (romacs-agent-options session) :romacs-git-write))
      (let ((romacs-agent-codex-arguments fatfingererr/agent-codex-git-arguments))
        (funcall original session resume))
    (funcall original session resume)))

(advice-add 'romacs-agent--argv :around #'fatfingererr/agent-git-argv)
(global-set-key (kbd "C-x C-a n") #'fatfingererr/agent-start-with-git)

;; New Claude sessions run at effort xhigh unless their start says otherwise.
;; No :model here: Claude Code's own default model is used.
;; Codex takes its model and effort from ~/.codex/config.toml.
;; The first entry is the default.
(setq romacs-agent-providers
      '(("claude" :config-dir "~/.claude" :effort "xhigh")
        ("codex" :config-dir "~/.codex")))

(defvar fatfingererr/agent-usage-sessions nil)
(defvar fatfingererr/agent-usage-timer nil)

(defun fatfingererr/agent-refresh-usage ()
  "Refresh configured agent accounts with the Limits view in the background."
  (require 'romacs-agent-limits-view)
  (with-current-buffer (get-buffer-create romacs-agent-limits--name)
    (unless (derived-mode-p 'romacs-agent-limits-mode)
      (romacs-agent-limits-mode))
    (unless romacs-agent-limits--asking
      (romacs-agent-limits-refresh))))

(defun fatfingererr/agent-start-usage-monitor ()
  "Start empty usage sessions and schedule account refreshes."
  (require 'romacs-agent)
  (dolist (provider '("claude" "codex"))
    (unless (assoc provider fatfingererr/agent-usage-sessions)
      (condition-case err
          (push (cons provider
                      (romacs-agent-start fatfingererr/config-directory nil
                                          "Usage monitor" provider))
                fatfingererr/agent-usage-sessions)
        (error (message "Romacs usage session %s failed: %s"
                        provider (error-message-string err))))))
  (unless (timerp fatfingererr/agent-usage-timer)
    (setq fatfingererr/agent-usage-timer
          (run-at-time 5 1800 #'fatfingererr/agent-refresh-usage))))

(add-hook 'emacs-startup-hook #'fatfingererr/agent-start-usage-monitor)

;; Keep tool calls compact in the transcript. RET opens the full details.
(setq romacs-agent-log-output-lines 0
      romacs-agent-log-thinking-display 'hide)


;; New runs use Romacs' own automatic tool approval.
(setq romacs-agent-approval-policy 'allow)

(defun fatfingererr/agent-allow-tool (session id)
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

(defun fatfingererr/agent-allow-tool-event (session event)
  "Auto-approve new tool requests from runs that recorded the ask policy."
  (when (and (eq romacs-agent-approval-policy 'allow)
             (eq (plist-get event :type) 'approval)
             (romacs-agent--live-p session)
             (eq (romacs-agent--policy session) 'ask)
             (romacs-agent--tool-call-p event))
    (run-at-time 0 nil #'fatfingererr/agent-allow-tool
                 session (plist-get event :request-id))))

(with-eval-after-load 'romacs-agent-actions
  (add-hook 'romacs-agent-event-functions #'fatfingererr/agent-allow-tool-event t)
  (maphash
   (lambda (_id session)
     (when (romacs-agent--live-p session)
       (maphash (lambda (id _request)
                  (run-at-time 0 nil #'fatfingererr/agent-allow-tool session id))
                (romacs-agent-approvals session))))
   romacs-agent--sessions))

(with-eval-after-load 'romacs-agent-log
  (dolist (buffer (buffer-list))
    (with-current-buffer buffer
      (when (and (derived-mode-p 'romacs-agent-log-mode)
                 (markerp romacs-agent-log--end))
        (romacs-agent-log-toggle-thinking romacs-agent-log-thinking-display)))))


;;; agents.el ends here
