<objective>
Use the Romacs skill `harvest-romacs` to preserve verified work for other
sessions while my main session continues. Read
`(my/agent-skill 'harvest-romacs)` through `romacs_eval` and follow it now.
</objective>

<project_worktree>
Use this session’s worktree if unambiguous, or enter its absolute path.
</project_worktree>

<current_goal>
Describe the main task and the repeated lookup, check, rule, or decision worth preserving.
</current_goal>

<shared_references>
List relevant files, exact buffer names, known commands, or evidence references. Leave blank if none.
</shared_references>

<workflow>
1. Confirm the Romacs instance and canonical worktree. Read project
   guidance, existing `.romacs/` recipes and the runtime index if present.
   Use the goal and shared references for focused inspection.
2. Find a small verified recipe, rule, regression case, decision, or
   resume note that saves another session a repeated step. Prefer the
   project’s working commands and functions. For a live operation, verify
   the project, owner, source, generation and input contract. Run a
   representative check and include a pertinent boundary case.
3. Persist the useful result in the worktree’s `.romacs/`. For Git
   worktrees, run `my/project-init` through Romacs and require `:ignored t`.
   Update `.romacs/runtime/INDEX.md` with the relevant note or recipe.
   Keep writes inside `.romacs/`, preserve concurrent edits, and leave
   credentials, conversation text and live handles out of the handoff.
4. Record the input versions, observed checks, pending evidence and the
   exact next-session action. Reread the saved index and verify its links.
   Give the next session a way to verify sources and reuse a live binding,
   rerun a recipe, or explicitly load an inspected helper in the current
   editor.
</workflow>

<deliverable>
Return the index and artifact paths, checks actually run, the exact
reuse instruction, and any unresolved dependency. Distinguish measured
improvements from expected benefits. If nothing verified is reusable,
report what is missing and skip the index update.
</deliverable>
