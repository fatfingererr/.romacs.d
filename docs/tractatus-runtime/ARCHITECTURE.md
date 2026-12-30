# Executable skills in a shared Romacs image

Try `M-x fatfingererr/logic-demo` after startup. Select `ready`, then press
`TAB` to see dependencies, a truth table and the previous snapshot.
`M-x fatfingererr/logic-end-view-task` releases the example. A noninteractive
`(fatfingererr/logic-demo)` cleans up automatically.

The prototype answers one question about one version of a module. Does it
have balanced delimiters and a single recognized definition of
`fatfingererr/plan-commit`? Role A runs the syntax test. B examines the AST
without needing A's answer. C requests the derived proposition. The demo runs
these roles sequentially on a private copy of the real file, shares its first
decision with a second task, then renames the definition in memory. The file,
agent conversations and repository remain untouched.

## System boundary

```mermaid
flowchart TD
    User[Planner or agent] --> Guide[agent-skill and SKILL.md]
    Guide --> Registry[logic-skill and allowlisted skill.el]
    Registry --> Task[World with pinned contract and ticket]
    Task --> Plan[agent-plan steps and selectors]
    Plan --> Worker[Authorized observer with role lease]
    Text[Source and revision] --> Worker
    Worker -->|event and evidence reference| Task
    Task --> Functions[Ground formulas and derived states]
    Functions --> View[Pictures and special-mode inspector]
    Functions -->|settled projection| Shared[agent-runtime publication]
    Shared -->|fetch and verify scope| Reader[Another task]
    Task -->|explicit save| Archive[Inert JSON history]
    Task --> Metrics[logic-stats]
    Ledger[ai-usage summary] --> Report[logic-measure]
    Metrics --> Report
```

The small core owns state transitions. A trusted skill supplies domain
meaning and verification. A planner chooses actions under the ordinary
Romacs authorization rules. None of the logical operators starts a process,
edits a buffer or submits an agent message.

## What already existed

The audit covers the working configuration of
[.romacs.d](https://github.com/fatfingererr/.romacs.d) and the agent client
in [romacs-windows](https://github.com/fatfingererr/romacs-windows).
Paths below are relative to this configuration.

| Component | Existing behavior and integration decision |
|---|---|
| [init.el](../../init.el) | Explicit ordered loads avoid shadowing built-in libraries. Load the core and view immediately after the plan module. Leave skill payloads lazy. |
| [agent-context.el](../../lisp/agent-context.el) | Existing live buffer context, symbol inspection and named Markdown reader. The guide list includes domain logic and logical reasoning. A visiting guide may have unsaved edits. |
| [agent-elisp.el](../../lisp/agent-elisp.el) | Bounded syntax analysis, lexical scope, references, calls and definitions. Use one AST and a selected definition count. Stop on incomplete structure. |
| [agent-runtime.el](../../lisp/agent-runtime.el) | Versioned publications, stale writer checks, report registry and invocation metadata. Wrap publish, fetch and release. Register `logic-stats`. |
| [agent-plan.el](../../lisp/agent-plan.el) | Ordered steps with field selectors, validated commits and scoped worker macros. Attach the plan to the generation and discard on advance or close. |
| [agents.el](../../lisp/agents.el) | Provider settings, accounts, limits and launch behavior remain in charge. No new advice on submission. |
| [ai-usage.el](../../lisp/ai-usage.el) | Existing automatic provider ledger and per-run summaries remain authoritative. Keep model units separate from local execution. |
| [Composer snippets](../../snippets/romacs-agent-composer-mode/) | Review, progress, handoff, test and Git prompts express intent. They can include a ticket and selected proposition. No snippet is a verification event. |

[query-romacs](../../skills/query-romacs/SKILL.md) routes reusable rules to
[domain logic](../../skills/domain-logic/SKILL.md) and evidence-backed
decisions to [logical reasoning](../../skills/logical-reasoning/SKILL.md).
[manage-romacs-plan](../../skills/manage-romacs-plan/SKILL.md) remains the
source for worker conventions. [romacs-commands](../../skills/romacs-commands/SKILL.md)
and [romacs-git](../../skills/romacs-git/SKILL.md) still govern searches and
direct Git operations. An agent checking a working tree must include local
edits in its source identity. A commit ID alone cannot describe those edits.

## New components and ownership

| File | Responsibility |
|---|---|
| [agent-logic.el](../../lisp/agent-logic.el) | Schema checks, pure truth functions, event admission, snapshots, sharing, archive and counters |
| [skill.el](../../skills/logical-reasoning/skill.el) | Ground vocabulary, goals and versioned observer for the example |
| [agent-logic-view.el](../../lisp/agent-logic-view.el) | Projection renderer and demonstration driver |
| [agent-runtime-work.el](../../lisp/agent-runtime-work.el) | Project-scoped operations and attribution of calls to sessions |
| [agent-runtime-tree.el](../../lisp/agent-runtime-tree.el) | Chapter and session views, project filters and diagnostics |
| [agent-project.el](../../lisp/agent-project.el) | Versioned project file and Git status reports |
| [agent-logic-tests.el](../../tests/agent-logic-tests.el) | Isolated ERT fixtures and end-to-end regression |

An agent can select a skill from the task description. The registry resolves a known symbol
to a trusted source file on disk. No directory scan or automatic execution
of downloaded content occurs. A task pins the data definition. A versioned
observer function lives in the shared Lisp image. Maintain older functions
while leased tasks still need them. A changed function body is outside the
schema equality check.

Within a single cooperative editor loop, agents interleave short synchronous
calls. Keep probes pure and non-yielding. Worker tokens prevent accidental
cross-task writes. Anyone able to execute arbitrary editor Lisp is inside the
trust boundary. Cross-process consensus, hostile-code isolation, automatic
replay after a crash and guaranteed delivery of agent messages are outside
the prototype.

## Reading guide

1. [Philosophical foundation](PHILOSOPHICAL_FOUNDATION.md) maps the seven headings.
2. [Elisp mapping](ELISP_MAPPING.md) records language and representation choices.
3. [DSL specification](DSL_SPECIFICATION.md) defines the grammar and validation.
4. [Knowledge model](KNOWLEDGE_MODEL.md) explains evidence, reuse and invalidation.
5. [Agent lifecycle](AGENT_LIFECYCLE.md) includes a runnable task and API boundaries.
6. [Emacs UI design](EMACS_UI_DESIGN.md) separates navigation and inference.
7. [Test plan](TEST_PLAN.md) gives commands, observations and limitations.
8. [Implementation roadmap](IMPLEMENTATION_ROADMAP.md) orders future extensions.
