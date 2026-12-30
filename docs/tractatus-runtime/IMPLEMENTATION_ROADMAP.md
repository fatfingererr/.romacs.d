# Implementation roadmap

## P0 · Working vertical slice

- [x] Keep source loading in the existing order and register a named guide.
- [x] Validate one literal macro, a typed ground vocabulary, capabilities,
  goals and an acyclic formula graph.
- [x] Compute classical tables and track evidence separately.
- [x] Pin contracts, task generations, session roles and source revisions.
- [x] Support replay-safe events, plan selectors, revocable publications,
  detached projections and explicit historical JSON.
- [x] Exercise the three roles on real source text, simulate an API removal
  and test isolation, invalidation, archive and cleanup.
- [x] Provide a keyboard inspector, role guide, tests and local metrics.

This slice is complete when a second task can fetch the original result,
cannot use it after a revision change and can distinguish a stale answer
from the newly verified negative one. The [test plan](TEST_PLAN.md)
documents which parts were exercised in the editor.

## P1 · Real development operations

Start with the [runtime tree](EMACS_UI_DESIGN.md) and
[verification plan](TEST_PLAN.md). They cover caller attribution,
temporary Lisp work, project reports and cross-session reuse.

1. Choose a second task with a different vocabulary. Specify exact object
   bindings, environment fingerprints and a narrow decision before adding
   syntax. Keep ordinary query and plan skills usable without logic.
2. Add an opt-in test runner with approved commands, fixed working directory,
   artifact IDs, exit status and source checks on both sides of execution.
   Represent timeouts and missing tooling as unavailable evidence.
3. Attach independent review findings with explicit criteria and reviewer
   identity. Protect meaningful independence through the host's identity
   and permission system. Role strings alone cannot enforce it.
4. Pair real model runs using the same checks in both arms. Keep the new
   workflow only if decisions stay correct under edits, retries and
   cancellation. Report the distribution of measured costs.

Exit test: change a file while a test process is running. Its late result
must never settle a newer generation or authorize deployment.

## P2 · Durable context and host integration

* Add a versioned archive migration strategy, retention limits, restricted
  artifact access and explicit deletion. Reattach by re-observing source
  identity and tool versions. Preserve historical authorship separately
  from the current confirmer.
* Document a Romacs delivery contract before automatic enrollment. It
  would need authenticated caller identity, stable task and intent IDs,
  cancellation and restart notifications, and a clear distinction between
  queue acceptance and delivered work. Keep explicit enrollment available.
* Add an owner-controlled, append-only correction protocol and a review
  view for conflicting claims. Retractions must cite the original event.
* Exercise two running editor processes. Use an external transactional
  store only if cross-process writes become a real requirement.

The current prototype requires no Romacs core patch. Strong isolation of
mutually untrusted agents or transparent durable queue reconciliation would
require host capabilities beyond this configuration's cooperative handles.

## P3 · Scale and interaction

Profile full declaration scans and repeated evidence unions before adding
reverse edges, per-claim event indexes or lazy recomputation. Compare each
optimized result against a full rebuild under randomized event order.
Add a synchronized matrix, source buttons, graphical dependency view and
side-by-side agent comparison only when the text views become limiting.
Preserve keyboard navigation and the separation of decimal labels and
dependency edges.

## P4 · Logic research gate

Keep the current interpreter propositional until a concrete task needs
more. For each proposed extension specify syntax, semantics, termination
and trust boundaries first. Finite-domain quantification needs a complete
domain. Temporal claims need a clock and an event order. Modal claims need
a relation between possible worlds. An external prover needs resource
limits and a checkable result. Do not let a proof about assumed inputs
become a new empirical observation.

## Operational rollback

Close tasks using their current tickets and release any private archives
according to local retention policy. To restore the previous startup path,
remove the five module entries, tree key binding and skill routing before
restarting. The existing usage ledger, plans, provider settings and Git
workflow do not require migration.
