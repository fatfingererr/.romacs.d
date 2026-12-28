;;; agents.el --- Agent sessions: harness arguments and accounts  -*- lexical-binding: t; -*-

;; Further arguments for every Claude agent: load the project's .claude plugin
;; (relative to the agent's project directory) and skip all permission prompts.
(setq romacs-agent-claude-arguments
      '("--plugin-dir" ".claude" "--dangerously-skip-permissions"))

;; New Claude sessions run at effort xhigh unless their start says otherwise.
;; No :model here: Claude Code's own default model is used.
;; Codex takes its model and effort from ~/.codex/config.toml.
;; The first entry is the default.
(setq romacs-agent-providers
      '(("claude" :config-dir "~/.claude" :effort "xhigh")
        ("codex" :config-dir "~/.codex")))

;;; agents.el ends here
