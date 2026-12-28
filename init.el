;;; init.el --- Personal Romacs configuration  -*- lexical-binding: t; -*-

;; Romacs reads ~/.config/romacs/init.el, which loads this file: install.ps1
;; adds that line.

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

;; Move between windows with Meta and the arrow keys (M-<left> and so on).
;; Meta rather than Shift: Shift with the arrows selects text.
(windmove-default-keybindings 'meta)

;; Every window's text two `C-x C--' steps below the stock 14 points:
;; 140 / 1.2^2 (`text-scale-mode-step') is about 97, so 9.7 points.
(set-face-attribute 'default nil :height 97)

;;; init.el ends here
