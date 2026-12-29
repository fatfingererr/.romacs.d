---
name: romacs-commands
description: Runs ripgrep through live Romacs Elisp for repository text searches and rg file inventories. Use whenever reaching for rg in a Romacs task.
---

<objective>
Run rg through romacs_eval. Use query-romacs for source analysis that should include unsaved editor changes.
</objective>

<quick_start>
For a known directory listing use `directory-files`. For an Elisp text query use `fatfingererr/agent-source-search`, which prefers visiting buffers. For rg's file selection or disk-wide text search use the following calls.

```elisp
(fatfingererr/agent-rg fatfingererr/config-directory nil nil
                      '("AGENTS.md" "init.el" "*module*" "*key*" "!*.lock"))
(fatfingererr/agent-rg fatfingererr/config-directory "keys|load|modules"
                      '("init.el"))
```
</quick_start>

<process>
Pass the directory, rg regexp or nil for file listing, optional paths, optional globs, and optional line limit. Pass each path and glob as a separate list item. The helper calls rg with separate arguments via process-file and disables user rg configuration for consistent results. It searches disk, including when a file is open in Romacs.

Read :status, :source, :lines and :more. Status 0 means success, 1 means no results, and other statuses indicate a failure. Narrow the path or glob if results are truncated. If rg is missing, use the applicable query-romacs helper or report that rg is required for the specific search.
</process>
