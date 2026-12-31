;;; ai-usage.el --- Record agent token usage -*- lexical-binding: t; -*-

(require 'json)
(require 'cl-lib)
(require 'seq)
(require 'subr-x)

(defvar my/ai-usage-mode)

(defgroup fatfingererr-ai-usage nil "Agent token usage." :group 'tools)

(defcustom my/ai-usage-file
  (expand-file-name "../.ai-usage/usage.jsonl"
                    (file-name-directory (or load-file-name buffer-file-name)))
  "Metadata-only token usage ledger."
  :type 'file)

(defvar my/ai-usage-run-id nil
  "Optional benchmark label. Run only one benchmark at a time per editor.")

(defun my/ai-usage-label (run-id)
  "Label subsequent usage with RUN-ID, or clear the label if empty."
  (interactive "sRun ID (empty clears): ")
  (when (and (not (equal run-id "")) (my/ai-usage--rows run-id))
    (user-error "Run ID already has recorded events"))
  (setq my/ai-usage-run-id (unless (equal run-id "") run-id)))

(defun my/ai-usage--value (object key)
  (when (hash-table-p object) (gethash key object)))

(defun my/ai-usage--counts (object names)
  (cl-mapcar
   (lambda (name key)
     (let ((value (my/ai-usage--value object key)))
       (cons name (if (natnump value) value :null))))
   '(input_tokens cached_input_tokens cache_creation_input_tokens
     output_tokens reasoning_output_tokens)
   names))

(defun my/ai--add-prefix (path)
  "Return a separator if PATH ends in an interrupted record."
  (let ((size (when-let* ((attributes (file-attributes path)))
                (file-attribute-size attributes))))
    (if (and size (> size 0)
             (with-temp-buffer
               (insert-file-contents-literally path nil (1- size) size)
               (not (eq (char-after (point-min)) ?\n))))
        "\n"
      "")))

(defun my/ai-usage--write (provider source scope id turn status counts)
  (let ((coding-system-for-write 'utf-8-unix)
        (path (expand-file-name my/ai-usage-file)))
    (make-directory (file-name-directory path) t)
    (write-region
     (concat (my/ai--add-prefix path)
             (json-serialize
              (append
               `((schema . 1) (timestamp . ,(format-time-string "%FT%TZ" nil t))
                 (provider . ,provider) (source . ,source) (scope . ,scope)
                 (run_id . ,(or my/ai-usage-run-id :null))
                 (session_id . ,(or id :null)) (turn_id . ,(or turn :null))
                 (status . ,status))
               counts))
             "\n")
     nil path 'append 'silent)))

(defun my/ai-usage--claude (event source)
  (let* ((counts (my/ai-usage--counts
                  (gethash "usage" event)
                  '("input_tokens" "cache_read_input_tokens" "cache_creation_input_tokens"
                    "output_tokens" "reasoning_output_tokens")))
         (input (alist-get 'input_tokens counts))
         (cached (alist-get 'cached_input_tokens counts))
         (created (alist-get 'cache_creation_input_tokens counts))
         (models (or (gethash "model_usage_since_last_result" event)
                     (gethash "modelUsage" event)))
         (model-counts (make-hash-table :test 'equal)))
    (when (hash-table-p models)
      (maphash
       (lambda (model usage)
         (when (hash-table-p usage)
           (let ((fields (make-hash-table :test 'equal)))
             (dolist (key '("inputTokens" "outputTokens" "cacheReadInputTokens"
                            "cacheCreationInputTokens" "thinkingTokens"
                            "cacheCreationEphemeral5mInputTokens"
                            "cacheCreationEphemeral1hInputTokens"))
               (let ((value (gethash key usage)))
                 (when (natnump value) (puthash key value fields))))
             (puthash model fields model-counts))))
       models))
    (setf (alist-get 'provider_details counts)
          `((input_tokens . ,input) (model_usage . ,model-counts)))
    (setf (alist-get 'input_tokens counts)
          (if (and (natnump input) (natnump cached) (natnump created))
              (+ input cached created)
            :null))
    (my/ai-usage--write
     "claude" source "turn" (gethash "session_id" event) (gethash "uuid" event)
     (if (eq (gethash "is_error" event) t) "failed" (or (gethash "subtype" event) "unknown"))
     counts)))

(defun my/ai--codex-sample (_state params)
  (when my/ai-usage-mode
    (condition-case nil
        (my/ai-usage--write
         "codex" "romacs" "thread_snapshot" (gethash "threadId" params)
         (gethash "turnId" params) "updated"
         (my/ai-usage--counts
          (my/ai-usage--value (gethash "tokenUsage" params) "total")
          '("inputTokens" "cachedInputTokens" "cacheWriteInputTokens"
            "outputTokens" "reasoningOutputTokens")))
      (error (message "Could not record Codex token usage")))))

(defun my/ai--codex-done (_state _reply params)
  (when my/ai-usage-mode
    (condition-case nil
        (let ((turn (gethash "turn" params)))
          (my/ai-usage--write
           "codex" "romacs" "turn_status" (gethash "threadId" params)
           (my/ai-usage--value turn "id")
           (or (my/ai-usage--value turn "status") "unknown") nil))
      (error (message "Could not record Codex turn status")))))

(defun my/ai--claude-result (event &rest _)
  (when my/ai-usage-mode
    (condition-case nil
        (my/ai-usage--claude event "romacs")
      (error (message "Could not record Claude token usage")))))

(define-minor-mode my/ai-usage-mode
  "Record local Codex and Claude token usage."
  :global t :group 'fatfingererr-ai-usage
  (dolist (entry '((romacs-agent--codex-token-usage-events . my/ai--codex-sample)
                   (romacs-agent--codex-turn-completed-events . my/ai--codex-done)
                   (romacs-agent--claude-result-events . my/ai--claude-result)))
    (if my/ai-usage-mode
        (unless (advice-member-p (cdr entry) (car entry))
          (advice-add (car entry) :before (cdr entry)))
      (advice-remove (car entry) (cdr entry)))))

(defun my/ai-usage-import (file run-id)
  "Import usage from CLI event FILE under RUN-ID."
  (interactive "fCLI event file: \nsRun ID: ")
  (when (or (equal run-id "") (my/ai-usage--rows run-id))
    (user-error "Choose a new, nonempty run ID"))
  (let ((my/ai-usage-run-id run-id)
        thread events)
    (with-temp-buffer
      (insert-file-contents file)
      (goto-char (point-min))
      (if (looking-at-p "[[:space:]]*\\[")
          (setq events (json-parse-buffer :array-type 'list))
        (while (not (eobp))
          (unless (looking-at-p "[[:blank:]\r]*$")
            (push (json-parse-string
                   (buffer-substring-no-properties (point) (line-end-position)))
                  events))
          (forward-line))
        (setq events (nreverse events))))
    (dolist (event events)
      (pcase (gethash "type" event)
        ("thread.started" (setq thread (gethash "thread_id" event)))
        ((or "turn.completed" "turn.failed")
         (my/ai-usage--write
          "codex" "cmd" "turn" thread nil (gethash "type" event)
          (my/ai-usage--counts
           (gethash "usage" event)
           '("input_tokens" "cached_input_tokens" "cache_write_input_tokens"
             "output_tokens" "reasoning_output_tokens"))))
        ("result" (my/ai-usage--claude event "cmd"))))))

(defun my/ai-usage--rows (run-id)
  (when (file-readable-p my/ai-usage-file)
    (with-temp-buffer
      (insert-file-contents my/ai-usage-file)
      (goto-char (point-min))
      (let (rows)
        (while (not (eobp))
          (let ((row (condition-case nil
                         (json-parse-string
                          (buffer-substring-no-properties (point) (line-end-position)))
                       (json-error nil))))
            (when (and (hash-table-p row) (equal (gethash "run_id" row) run-id))
              (push row rows)))
          (forward-line))
        (nreverse rows)))))

(defun my/ai-usage-summary (run-id)
  "Summarize RUN-ID, using only the latest snapshot for a fresh Codex thread."
  (interactive "sRun ID: ")
  (let* ((rows (my/ai-usage--rows run-id))
         (groups (delete-dups
                  (mapcar (lambda (row)
                            (mapcar (lambda (key) (gethash key row))
                                    '("provider" "source" "session_id")))
                          rows)))
         (turns (seq-filter (lambda (row) (equal (gethash "scope" row) "turn")) rows))
         (snapshots (seq-filter (lambda (row) (equal (gethash "scope" row) "thread_snapshot")) rows))
         (counts (if snapshots (last snapshots) turns))
         (statuses (mapcar (lambda (row) (gethash "status" row))
                           (seq-remove (lambda (row) (equal (gethash "scope" row) "thread_snapshot")) rows)))
         result)
    (unless (= (length groups) 1)
      (user-error "Expected a run ID belonging to one provider, source and session"))
    (when (and snapshots turns)
      (user-error "Run mixes snapshots and per-turn usage"))
    (setq result
          (cons (cons 'statuses statuses)
                (mapcar
                 (lambda (key)
                   (let ((values (mapcar (lambda (row) (gethash key row)) counts)))
                     (cons key (if (and values (cl-every #'natnump values))
                                   (apply #'+ values)
                                 :unknown))))
                 '("input_tokens" "cached_input_tokens" "cache_creation_input_tokens"
                   "output_tokens" "reasoning_output_tokens"))))
    (when (called-interactively-p 'interactive)
      (message "%S" result))
    result))

(provide 'ai-usage)
;;; ai-usage.el ends here
