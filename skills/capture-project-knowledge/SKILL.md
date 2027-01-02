---
name: capture-project-knowledge
description: Captures or refreshes an evidence-linked Romacs project knowledge graph and a handoff during active work or from a new session in the same worktree. Use for project checkpoints, decision capture, and mid-task handoffs.
---

<objective>
Turn a bounded piece of ongoing project work into a durable graph of
components, decisions, rules, checks, and open questions. Make the result
useful to a fresh session that has only the worktree and this artifact.
</objective>

<quick_start>
In the new Romacs session, call `romacs_eval` with
`(my/agent-skill 'capture-project-knowledge)` and follow the returned skill.
Use the absolute project worktree as the session directory or supply it
explicitly. A topic, a few file paths, or a short handoff improves the
capture. The skill can also start from the worktree alone when its root
is unambiguous. [Copyable English prompt](PROMPT.md).
</quick_start>

<process>
1. **Pin scope and workspace.** Use query-romacs. Identify the editor
   instance and resolve the local worktree root with its project guidance,
   branch and HEAD where available, and relevant dirty files or buffers.
   Prefer the supplied root and focus. Otherwise use the session working
   directory and a small set of current changes or explicit project entry
   points. If multiple roots fit, ask which one. Record what the capture
   covers. Treat HEAD as a baseline and track relevant inputs independently.
2. **Read narrowly.** Read existing project guidance and any prior graph at
   `.romacs/knowledge-graph.md`. Inspect only relevant source, tests, docs,
   authorized artifacts, and handoff text the user supplied. Use
   `my/project-read` for complete inputs, and `my/agent-context` for live
   buffer identity and tick when needed. Label disk and live-buffer
   observations and distinguish unsaved edits from saved behavior. Record
   path, line or symbol, source kind, and revision or content fingerprint
   when obtainable. Use one bounded query for several file selections if
   the runtime provides `project-pick`. Skip broad session history,
   transcripts, private buffers, credentials, raw payloads, and unrelated
   project state.
3. **Extract reusable knowledge.** Resolve key components and their
   relationships. Capture decisions with rationale and relevant alternatives
   only when the evidence supports them. Record rules with conditions and
   exceptions, test intent separately from observed test results, and open
   questions with an actionable check. Treat handoff text as reported,
   declaration or source as evidence of what it describes, and runtime
   outcomes as verified only against the specifically observed inputs.
   Use the existing runtime/skill indexes sparingly for matching project
   context. Reuse typed rules or settled projections only after verifying
   their owner, version, and live scope. Record durable references rather
   than session handles, leases, or live objects.
4. **Merge and revalidate.** Use the data contract below. Keep IDs stable
   by semantic identity and deduplicate relationships. Preserve out-of-scope
   entries and their last checked revision. Recheck changed or relied-on
   sources before treating statements as current. Mark invalidated entries
   stale, preserve incompatible observations as conflicting, and link a
   supported replacement as superseding its predecessor. Preserve the
   prior scope and cited basis when a new session only sees part of it.
5. **Publish locally or preview.** Unless asked for preview, for an
   authorized external Git worktree follow romacs-git and call
   `(my/project-init root)` before writing. Require `:ignored t`, confirm
   the destination remains untracked and under the canonical root, and
   preserve any unsaved graph buffer. Make `.romacs/knowledge-graph.md` the
   sole persistent artifact. For a preview, unavailable local setup, or
   unresolved destination conflict, return the graph and handoff in chat.
   Keep application files, Git history, and other sessions' buffers outside
   the write scope.
</process>

<data_contract>
Use a single Markdown document with a short handoff at the top, a small
Mermaid view of the relevant subgraph, readable evidence links, and exactly
one fenced JSON block as the canonical graph. Derive the view from the
JSON. The handoff states the current goal and scope, the findings that
affect the active work, pending questions, and the next check.

The JSON object has `schema_version` (integer 1), `worktree` (canonical
local root), `snapshot` (UTC capture time, branch/HEAD when known, and
capture scope), and arrays named `nodes`, `edges`, and `evidence`.

- A node has `id`, `kind`, `label`, `summary`, `status`, and
  `evidence` (an array of evidence IDs). Useful kinds include component,
  artifact, decision, rule, check, and question.
- An edge has `from`, `relation`, `to`, `status`, and `evidence`.
  Use the triple as its key. Prefer explicit predicates such as
  depends-on, implements, governed-by, checked-by, blocks, or supersedes.
  `checked-by` points from a covered component or rule to its check.
  A claim that the check passed needs separate execution evidence.
- An evidence row has `id`, `kind` (for example disk, buffer, handoff,
  or check-result), `locator` (prefer project-relative path with line or
  symbol), and a short `note` stating what it supports. Include a
  `revision` when known and an `observed_at` UTC timestamp. Include a
  buffer content fingerprint and whether it was unsaved when applicable.
  Each row describes an observation at its own revision and time.
- Status values are verified, reported, inferred, unknown, stale,
  conflicting, and superseded. A verified row needs direct supporting
  evidence for the exact claim. Questions can have an empty evidence
  list. Use evidence or a linked open question for tentative edges.
</data_contract>

<write_and_check>
Parse the prior JSON before merging. If it is malformed, uses an unknown
schema version, or names a different worktree, preserve it and produce a
preview. Before writing, check relevant input revisions again. Stage the
new document in a temporary sibling file and parse its JSON. Check for
unique node and evidence IDs, unique edge triples, resolvable endpoints
and evidence IDs, and supporting evidence for verified claims. Escape
Mermaid labels and use safe derived Mermaid IDs.

For cooperating sessions, use an exclusive sibling lock during the commit.
Under the lock compare the current graph contents with the version read
for the merge and check for unsaved graph edits again. If the file or
buffer changed, re-read and re-merge against fresh inputs or return a
preview. Replace the file in one rename, clean up only your temporary
files and lock, and re-read the result. Preserve a lock owned by another
session. In preview, skip project initialization, locks, and writes.
</write_and_check>

<success_criteria>
A new session can find the current goal, trace important claims to their
sources, spot stale or missing evidence, and choose the next check. The
final response links the saved graph or states why it is a preview,
summarizes new, updated, and invalidated knowledge with open gaps, and
identifies the best next check. Report test execution only when observed.
</success_criteria>
