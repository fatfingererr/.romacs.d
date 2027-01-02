---
name: harvest-romacs
description: Saves verified Romacs project work under the current worktree’s .romacs/ directory for reuse in running sessions. Use for mid-task handoffs, repeated project checks, or preserving a working rule.
---

<objective>
Capture one or more verified results that save a later Romacs session a
repeated lookup, test setup, decision, or calculation. Leave a short
handoff the next session can inspect and use in the running editor.
</objective>

<quick_start>
Identify the editor with `romacs_identity`. Use that instance in
`romacs_eval` to read `(my/agent-skill)` for query-romacs. Resolve the
canonical worktree from the supplied root or this session’s actual project.
The selected window may belong to another project. Clarify the root before
writing if those sources leave it ambiguous.

Read project guidance and the relevant entries in
`.romacs/runtime/INDEX.md` when present. Choose one recurring operation or
open check and use the steps below. The
[English side-session prompt](references/side-session-prompt.md) provides
the invocation with the goal and references.
</quick_start>

<essential_principles>
- Scope inspection to the shared task and references. Keep credentials, raw
  customer data, private conversation text, and live handles out of artifacts.
- Check canonical containment before reading or writing runtime entries and
  following their links. Keep side-session writes within the authorized
  worktree’s `.romacs/`. For Git worktrees, read romacs-git, run
  `(my/project-init root)` with the absolute worktree root, and require
  `:ignored t` before writing. Keep those files outside the Git index.
  For non-Git worktrees, verify the explicitly authorized root and report
  the visibility of saved files.
- Before reusing a live binding, check editor, worktree, source, generation,
  contract, and inputs. Inspect and explicitly load any trusted named local
  helper on demand. Preserve active definitions with older semantics.
- Archived results are references for rechecking. For live decisions, use
  `logical-reasoning` with the current source revision and actual session role.
</essential_principles>

<workflow>
1. **Find existing work.** Read only the relevant project recipes, explicitly
   named buffers, and artifact references. Use `my/project-read` for content
   and source hashes, `project-pick` for several filters over a checked
   snapshot, and `my/agent-context` for named buffers. For reusable logic,
   read domain-logic, query `my/skill-index` in the project session, and
   resolve a verified name with `(my/skill-ref name generation)`.
2. **Verify a candidate.** Reuse a working command or operation where possible.
   Run the smallest relevant check on current inputs and include a useful
   boundary or counterexample. Keep a recipe, projection, regression case,
   evidence-backed decision, or a resume note with a specific open check.
   Measure comparable work before claiming a speedup. Mark unsaved-only
   or missing evidence as pending and explain how to check it again.
3. **Save the handoff.** Update `.romacs/runtime/INDEX.md` with the topic,
   relative artifact link, when it applies, and what to verify first.
   Link an existing recipe or save a focused topic note in that directory.
   Record the goal, relevant source paths and versions, observed results,
   reuse or rerun steps, and pending checks. For content-sensitive evidence,
   use the relevant file hashes and tool or policy versions. Include the
   effects of dirty files and unsaved buffers when assessing revision.
   Add Elisp only when it makes a verified operation easier to rerun. Use
   a distinct project-prefixed `my/` name of at most 20 characters with
   a docstring for inputs, output and visible effects. Use a new symbol for
   changed semantics or a name already owned by another binding.
4. **Verify the next-session path.** Write supporting material before its
   index entry. Guard edits with the current tick or file revision and
   preserve unrelated entries when merging. Reread the saved index and
   artifact. In the consuming project session, check applicability, sources
   and revisions before reusing the live binding, running the authorized
   recipe, or explicitly loading the inspected helper. Load local files and
   check ownership separately from editor configuration queries. Confirm
   the live generation with `my/skill-index`. Keep the global registry for
   project-independent reports. Use `my/logic-resume` for an available
   historical checklist and acquire a current lease before recording facts.
</workflow>

<success_criteria>
- The next session can locate the artifact through the project index, verify
  inputs, and use it in the current editor.
- The handoff identifies actual checks, source versions, pending evidence,
  and the exact next step. If the work yields no verified reusable finding,
  report the gap and skip the index update.
</success_criteria>
