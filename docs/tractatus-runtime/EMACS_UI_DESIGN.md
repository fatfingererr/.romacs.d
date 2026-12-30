# Romacs Runtime Tractatus and task inspector

## Runtime tree

Reload the configuration with `M-m f e R`. Open the tree with `M-m f e t`
or `M-x fatfingererr/runtime-tree`. The buffer is `*Romacs Runtime Tractatus*`.
The seven chapters organize the account of a project. Evidence and dependency
edges determine what follows from observations. The tree works without an active task.
The default view groups declared domain work by the seven chapters. Press `a`
to expand the definitions and see their origins. Press `x` and then `a`
to follow project, agent, session, model and turn. Press `f` to inspect
the complete editor registry, including configuration and demo tasks.

| Key | Action |
|---|---|
| `TAB`, `RET`, click | Toggle the current branch |
| `n`, `p` | Move down or up |
| Left, right | Fold or visit the parent, expand or visit the first child |
| `1` through `7`, `o` | Open a chapter or Others |
| `a`, `0` | Expand the current projection or collapse all branches |
| `P` | Focus the project at point from its row or any descendant. Elsewhere, open the picker |
| `/`, `u` | Choose a project or clear the filter |
| `x` | Toggle domain definitions and domain work grouped by session |
| `d` | Toggle evaluator diagnostics, untyped operations and tool history |
| `f` | Toggle AI work and the full editor registry |
| `i` | Validate the selected task generation and open its inspector |
| `l` | In the full view, load the bundled logical-reasoning contract |
| `g`, `q` | Refresh or quit the view |

### Domain definitions

Press `P` on `project: store` to restrict all seven chapters at once.
The header shows the selection. Item counts, session counts, related events
and diagnostic activity follow the selected project. The picker uses full
roots when projects share a name. The selection is local to this buffer and
survives refresh and view changes. The full registry (`f`) always shows the
entire editor. Returning to the AI tree restores the selection.

Chapter rows show the number, title and item count. Group labels put the
type first. Definitions keep their types in parentheses and use the bold
`fatfingererr/runtime-tree-definition` face inherited from `font-lock-type-face`.

Both business projections read explicit project operations, logical contracts,
their worlds and claims, and named plans and workers. They never read tool
logs. Ordinary bindings, shell commands, report calls, publications and
JavaScript helpers remain in diagnostics. An empty chapter means no matching
declaration was captured. Existing sessions can use the `domain` composer
snippet. New agent launch notes point to the
[domain-logic skill](../../skills/domain-logic/SKILL.md) and the
[logical-reasoning skill](../../skills/logical-reasoning/SKILL.md) for
data-backed decisions, audits and scenario comparisons.

Within one project and task generation the chapter view places each derived
claim under its latest recorded state. Expand the claim to see prior events.
For example, a goal awaiting evidence in chapter 7 moves to chapter 5 after
verification. Contradictory evidence can move it back. The session view
retains each contributor's original events. Refresh reads recorded metadata
only. A live source check still requires the task inspector.

Each chapter groups items by project. Expand a task to select a generation
or a skill to select a version. Definitions open onto events, then agent,
session, model and turn. The initial view opens the groups down to each
definition. Refresh preserves folded branches. Names containing a slash
remain intact.

The [attribution module](../../lisp/agent-runtime-work.el) obtains the caller
from the Romacs tool bridge. It records project, harness, optional role and
parent, session, model, input sequence and a host turn hint. Only callers
with a known external local project qualify. Configuration sessions, calls
explicitly mentioning the configuration path or its directory variable,
manual evaluations, the demo and bundled skill loader are excluded.
Attribution depends on the synchronous call context. It cannot identify
every indirect access to the configuration.

```elisp
(fatfingererr/define-skill-function shop-eligible-p defrule (gross refund threshold)
  "Qualify when net spend reaches the reward threshold"
  (>= (- gross refund) threshold))
(shop-eligible-p 1200 200 1000)
```

A project session running the example creates a chapter 5 item. The first
type is the declared role. The second identifies the Lisp implementation.
Expand it to inspect parameter names, creator and subsequent use.

```text
5  Truth functions  [1]
  project: store
    shop-eligible-p  (defrule) (defun)  [v27] — Qualify when net spend reaches the reward threshold
      event: Called x10
        agent: codex
      event: Defined (gross refund threshold)
        agent: claude
```

| Chapter | Example types |
|---|---|
| 1 World | `defworld`, `defstate` |
| 2 Facts | `defobject`, `defrelation`, `deffact`, `defobserver` |
| 3 Logical picture | `defpicture`, `defprojection` |
| 4 Propositions | `defproposition`, `defhypothesis`, `defconstraint` |
| 5 Truth functions | `defrule`, `defvalidator`, `definvariant` |
| 6 General form | `defworkflow`, `defaction`, `defgoal`, plan workers |
| 7 Limits | `deflimit`, `defcapability`, unresolved claims |

Use `fatfingererr/define-skill-macro` with the same syntax for actual domain
syntax. Original chapter names still work. Typed definitions require a
one-line public purpose of at most 120 characters. Roles label behavior.
For verified claims, use `define-logical-skill` and record evidence. Macro
expansion and successful function return have independent event types.

`fatfingererr/skill-index` returns live definitions in the current caller's
project. `fatfingererr/skill-ref` checks a handed-off name and generation.
Verify the same editor first. Names occupy the editor's Lisp namespace, so
use unique project prefixes. Rebinding retires the previous definition.
The registry uses weak function keys. Active registrations survive event
eviction and configuration reloads. Restarting clears the registry and
rings. This is cooperative attribution, not a security boundary.

### Diagnostics

Press `d` for low-level operations. The two rings retain 1,024 skill events
and 2,048 evaluator summaries. Repeated calls to one operation within one
evaluation share a count. Source scans are bounded and skip quoted data.
The tree stores identifiers, public purposes and declaration metadata.
Keep personal data and secrets out of these fields. It retains no call
arguments, return values or history source text. Cross-session fetch counts
use a distinct publication generation and reader session with a retained
publisher. This measure is separate from domain function use.

Session history reads at most 16 pages of the latest recorded run for up
to eight external sessions. A change in log size or modification time
triggers a rescan. Only events following a visible
input or agent arrival are grouped. Each recent input number is local to
its retained window. A missing model stays unknown. Repeated tool names and states
are counted within one turn. An unmatched start means completion is unknown.
History may overlap the live skill events. The counts have different units.
Tool summaries cannot reconstruct a missing definition or prove authorship.
One JavaScript submission containing a possible bridge call counts once,
even inside a loop. Only recognizable literal wrappers can yield a partial
Lisp syntax sample. Source counts include untaken branches. JavaScript
`store` and `load` stay under Others. The tree never executes log text.
Diagnostics show coverage limits, unpaired starts and partial syntax scans.

### Read-only project reports

The [project reports](../../lisp/agent-project.el) use a canonical external
root. Both recheck the source before fetching the prior snapshot. A pinned
handle fails on change. An unpinned request can build a replacement.

```elisp
;; Use the current external project's absolute directory as root.
(let* ((r (fatfingererr/runtime-run 'project-files root "docs/" 0))
       (h (plist-get r :handle)))
  (plist-get (fatfingererr/runtime-run 'project-files root "docs/" 3 h) :result))
(plist-get (fatfingererr/runtime-run 'project-git root) :result)
```

Git checks worktree identity and porcelain v2 branch and status records.
Edits that leave status unchanged need a separate content check. The file
index covers existing visible names, skipping symbolic links, dot entries
and the directories in `ffp--skip`. It stops with an error above 2,000
entries. It fingerprints metadata and visiting buffer ticks. It reads no
file bodies. Queries return up to 50 matching paths. Use
`fatfingererr/project-release` with the exact handle to release a snapshot.
In the full tree, open **1.11 Shared publications** for stored versions
and hit counts. Refreshing this view does not check freshness.

### Full registry

The [browser](../../lisp/agent-runtime-tree.el) groups registered structures
by their declared role. Each numbered branch also lists the available public
Lisp operations that implement it.

| Chapter | Runtime contents |
|---|---|
| 1 World | Tasks, revisions, history and shared publication identifiers |
| 2 Facts, objects and states of affairs | Registered and pinned logical spaces, relation signatures and recorded events |
| 3 Thought and logical picture | Session roles, task projections and reuse counters |
| 4 Propositions | Numbered formulas, direct dependencies and known unloaded skill paths |
| 5 Truth functions | Recorded derived states and classical truth tables |
| 6 General form of propositions | Unary and binary joint negation, goals and attached plans |
| 7 Limits of language | Role capabilities and tasks with unresolved claims |
| Others | Unassigned sessions, independent plans, report contracts, features and other bound Lisp names |

Refreshing reads recorded metadata without running source probes, reports
or observers. Treat the display as a snapshot. The task inspector checks
the live generation before entry. Selection and expanded paths survive
refresh when their identities still match. An expired selection falls back
to a visible ancestor. The tree does not reassign a role or create a task.

The Lisp namespace is indexed only when expanded. Alphabetical pages bound
each level to 80 entries. Configuration names are grouped separately.
Ordinary symbols with both a function and variable binding can appear in
both lists. Variable values, session messages and published payloads stay
out of the tree. Evidence references and session IDs may still be private.
Quitting the tree leaves all tasks running.

## Use the inspector

1. Run `M-x fatfingererr/logic-demo`. For a live task use
   `M-x fatfingererr/logic-inspect` and choose its name.
2. Read the source and revision at the top. The selected goal is marked `>`.
   Press `n` or `p` to wrap through claims. Follow a button with `RET` or a click.
3. Press `TAB` to cycle evidence, graph, table and history. Press `g` to
   refresh the pinned generation. A stale view reports unavailability.
4. Press `q` to leave the view. To cancel or release a task deliberately
   run `M-x fatfingererr/logic-end-view-task` and confirm the prompt.

The demo keeps its final task for inspection. Release it before repeating
the command. The second source is a modified private copy, so its digest
differs from the file on disk. The previous result appears on the history
page. Switching a page never reruns the source checks.

```text
2  States of affairs
     2.04   syntax     true    confirmed
     2.06   surface    false   confirmed
5  Truth functions
     5.01   checked    false   inferred
     5.1    blocked    true    inferred
6  General form
 >   6.1    ready      false   inferred

graph   ready   (not blocked)
checked   requires  syntax surface
blocked   requires  checked
ready     requires  blocked
```

## What stays synchronized

[tractatus.el](https://github.com/RyanKung/tractatus.el) presents related
reading, graph and matrix views. Its
[view implementation](https://github.com/RyanKung/tractatus.el/blob/main/lispm-tractatus.el)
keeps a reading selection, changes the projection and renders again.
The transferable idea is the persistence of the selected relation when
the presentation changes. A selection or a possible-state toggle must
never assert a fact in a real task.

The Romacs implementation stores the generation ticket, claim ID and page
in buffer-local variables. Buttons close over IDs. Every refresh rebuilds
from one validated world. Chapter strings and decimal labels determine
display order and indentation. Immediate dependencies determine the graph.
The historical view compares the same claim across generations. The truth
table varies only its direct inputs and can contain combinations that the
whole graph cannot realize. An elementary claim shows its two assignments.

| View | Current representation |
|---|---|
| World and numbered browser | All seven headings, truth and evidence status, selected claim |
| Logical space | Inspect `:objects` and `:relations` through `logic-skill`. The graph page lists dependencies and external leaves. |
| Evidence | Event ID, role, session, event type, signed result and reference |
| Task and handoff | Goals, claimed roles, publication handle and `plan-next` brief |
| Agent comparison | Use `(fatfingererr/logic-compare left right)` on detached pictures. Separate graphical comparison is deferred. |
| History | Prior claim rows labeled by revision. Use `logic-history` for complete records. |

## UI choices

[LispM UI](https://github.com/LispMachineLab/lispm-ui) demonstrates
composable layouts, focus, theming, SVG and terminal-friendly rendering.
The prototype uses plain text and buttons to preserve keyboard access
and avoid a new dependency. A future matrix and SVG graph can share the
same selection and actions. Always retain the textual edge list.

`define-derived-mode` builds on `special-mode` with an inherited sparse
keymap, text properties and `insert-text-button`. An optional
`define-minor-mode` could highlight a source location without owning a
task. Overlays must be dropped when the buffer tick changes. No global
hooks, advice or timer polls are needed for a small explicit inspector.

`defvar-keymap` and `define-keymap` are concise alternatives to the current
portable bindings. `tabulated-list-mode` suits a sortable cross-task
inventory. `ewoc` can update individual nodes if full redraw becomes costly.
Org export could support a human review record with escaped inert content.
No export should create executable source blocks from external observations.
See the [Emacs mode documentation](https://github.com/emacs-mirror/emacs/blob/master/doc/lispref/modes.texi)
for derived modes and tabulated lists.
