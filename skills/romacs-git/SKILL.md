---
name: romacs-git
description: Runs Git directly through Romacs Elisp. Use for Git status, diff, history, staging, commits, pushes, fetches, branch checks, and upstream verification in Romacs.
---

<objective>
Run Git through the live Romacs editor with an explicit repository directory and separate executable arguments. This applies to reads and authorized mutations. Never route Git through PowerShell, CMD, Bash, or another shell. Honor the active sandbox and approval requirements. If a required approval cannot be obtained for direct execution, report the blocked operation.
</objective>

<quick_start>
For project-local Romacs files always use `(fatfingererr/project-local-init root)`
before writing under `.romacs/`. This explicit setup verifies the worktree root,
rejects already tracked paths and checks Git's local `/.romacs/` exclusion.
Require `:ignored t`. Never untrack files automatically or stage this directory.

Call the Romacs MCP eval tool (`romacs_eval`) with a focused form. Use the known repository directory, or resolve it from a relevant live buffer with `locate-dominating-file` and verify it with Git. For example:

```elisp
(let ((default-directory (file-name-as-directory repository-directory)))
  (with-temp-buffer
    (let ((status (process-file "git" nil '(t t) nil "status" "--short" "--branch")))
      (list :status status :output (buffer-string)))))
```

For a final status and whitespace check after a package or configuration edit,
call `(fatfingererr/agent-git-worktree-check fatfingererr/config-directory)`.
Pass relative paths as additional arguments to scope both checks. Inspect
`:worktree` and `:diff-check` separately. The latter covers unstaged tracked
changes, so validate new files separately.

Use `process-file` for Git commands and `call-process-region` for Git commands that consume a patch on stdin. Pass filenames as separate arguments after `--` where supported. Inspect exit status before using the result. If the Romacs tool or Git executable is unavailable, report that dependency, and keep Git out of the shell.

For a Git-backed package install, a remote check uses
`(process-file "git" nil '(t t) nil "ls-remote" URL "HEAD")` in a temporary
buffer. A shallow checkout similarly passes `"clone" "--depth" "1" "--" URL DESTINATION`
as separate arguments. Check network approval before either call and write
permission for the clone destination. If the direct tool cannot obtain
required approval, report the blocker.
</quick_start>

<process>
1. Read status, the full relevant diff, and the staged diff in Romacs. For a push, also check the current branch, upstream, ahead/behind counts, and commits that will be published. Use `process-file` with separate arguments for each check. For clean patch text, capture stdout separately from stderr with a destination of `(t nil)`, or capture stderr separately when diagnostics are needed.
2. Review scope, preserve unrelated changes, check the candidate files and patch for secrets, and run the repository's relevant checks before staging or committing. Stop on failed required checks or sensitive content.
3. For partial staging, read `git diff --no-color -- FILE`, select the task-owned hunks in Elisp, and retain the file headers. Check the exact patch with `(fatfingererr/agent-git-patch-check repository-directory selected-patch)`. This returns `:status` and `:output` and leaves the index untouched. Continue only on status zero. If a hunk mixes scopes, isolate the task changes and run the check again. Stage the same literal UTF-8/LF patch with `call-process-region` and `git apply --cached -` when authorized. For whole-file staging, call `git add --` with only the intended paths.
4. Before a mutation, verify authorization and any required approvals. Run authorized Git mutations directly from Elisp. Do not use Romacs to bypass a sandbox or approval gate. If a required approval or network permission is unavailable through a direct path, stop the affected action and report the exact blocker. Verify the staged diff before committing. Follow repository conventions, and use an imperative English subject of at most 72 characters and a short body wrapped at 72 columns when the user requests that format.
5. Push only to the authorized upstream. Get explicit authorization for `main` or `master` when the user requires it. Never force-push or rewrite published history. Stop on divergence, rejected pushes, or failed hooks. Verify the resulting HEAD, committed paths, upstream ref, and ahead/behind counts through Elisp.
</process>

<success_criteria>
Git ran directly through Romacs Elisp. The result reflects Git's exit status and verified repository state. The report names any omitted work or operation blocked by missing access or approval.
</success_criteria>
