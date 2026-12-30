# Evidence and knowledge reuse

## Three kinds of identity

* A contract is identified by skill symbol and positive version. The content
  is also compared on reuse.
* A snapshot is identified by the source and revision within that contract.
  Use a project-qualified source and a digest covering all relevant inputs.
  A timestamp alone may collide. Revisions are compared as strings.
* A task generation is `(task logic editor-id serial)`. Within it, a
  proposition has a claim ID and each attestation has an event ID. Event
  names can recur in another generation. Retain the whole ticket.

The private world holds `ticket spec source rev probe roles events states
history plan publication visits hits elapsed`. A lease is `(ticket role
session)`. One event looks like this.

```elisp
(:id "api" :claim surface :kind confirmed :truth true
 :ref "agent-select: unique fatfingererr/plan-commit"
 :role b :session "demo-review")
```

Evidence references are short identifiers or check descriptions. A production
observer should identify a retained artifact and include tool and environment
versions in the source scope where relevant. The example retains no file
content. An authorized observer can still make a mistake.

## Truth and evidence are separate

| State | Truth | Meaning |
|---|---|---|
| `unknown` | nil | No supporting record exists |
| `unverified` | nil | A hypothesis exists |
| `observed` | nil | An observation awaits confirmation |
| `confirmed` | true or false | All confirmations agree |
| `conflict` | nil | Both signs were confirmed |
| `stale` | nil | Prior evidence belonged to another revision |
| `inferred` | true or false | Every input is settled and the formula has been interpreted |

A typed expression outside the declared task vocabulary raises an error.
The system never silently creates a new unknown claim. Raw observations and
hypotheses remain inspectable even after confirmation. Only confirmations
supply truth. Opposing confirmations accumulate and block publication.
The prototype has no in-place retraction. Correct the observation process
and use a new task or a new genuine revision, preserving the old record.

A compound requires every dependency to settle. A single reason is displayed
in priority order `conflict, stale, unknown, unverified, observed`. Inspect
the graph to see other causes. Even `(or p q)` with confirmed `p` true waits
for `q`. This conservative publication policy is distinct from evaluating
the formula with a complete Boolean assignment.

## Updating a world

```mermaid
flowchart LR
    A[parse event] --> S[syntax]
    B[api event] --> U[surface]
    S --> C[checked]
    U --> C
    C --> X[blocked]
    X --> R[ready]
    R --> P[detached publication]
```

A novel event invalidates the task's publication. The engine walks
declarations once in topological order, adding affected IDs to a dirty
list. Only intersecting descendants are recomputed. A new syntax event
visits `syntax checked blocked ready`, leaving `surface` alone. Results
carry the union of supporting confirmation IDs. This includes negative
evidence. An identical retry returns `duplicate` and leaves counters and
publication unchanged. A conflicting payload under the same ID is rejected.

The design borrows explicit justifications from
[Doyle's truth maintenance system](https://www.sciencedirect.com/science/article/pii/0004370279900080)
and dependency-sensitive recomputation from work such as
[Adapton](https://matthewhammer.org/adapton/). It uses eager recomputation
and a scan over small declarations. Atom updates scan the event list.
Association lookups and membership tests are linear. There is no minimal
explanation search, assumption-based backtracking or lazy dependency engine.

## Snapshots, sharing and retention

`logic-advance` stores the old picture plus events, releases the publication,
discards the plan and worker aliases, changes the ticket and clears leases.
Previously supported atoms become stale. Untouched unknowns stay unknown.
Derived states are recomputed. `logic-history` returns detached snapshots,
newest first. A revision probe mismatch rejects current reads and writes
until the owner advances or closes. Without a probe the snapshot is fixed
by the caller and there is no watch on external changes.

`logic-publish` sends a settled projection to `runtime-publish`. The version
encodes skill, version, source and revision. The returned publication handle
is distinct from a task ticket. Replacing a publication requires the previous
handle. `logic-reuse` checks both task generations, the owner's active handle
and exact scope, then returns a copy. It leaves the reader's truth unchanged.
A previously delivered copy is historical data. Fetch again before an action.
Use `logic-evidence` on the origin with a valid lease to inspect artifacts.

`logic-compare` reports IDs differing in scope, formula, state, truth or
evidence IDs, including missing IDs. Two tasks may use identical event labels.
Compare tickets and event details separately when authorship matters.

Editor sessions share the live image until `logic-close` or process exit.
For a cross-restart record, a publisher may explicitly run the following
with a unique key in an authorized local directory.

```elisp
(fatfingererr/logic-save c "review-001")
(let ((doc (fatfingererr/logic-archive "review-001")))
  (length (gethash "frames" doc)))
```

The default Git-ignored path is `.ai-usage/logic/world-review-001.json`.
The writer uses a temporary file and refuses replacement. Keys contain
1–80 ASCII letters, digits, underscores or hyphens. Schema 1 stores the
source, skill, version and oldest-first frames with revision, generation,
claims, formula strings, dependencies, truth, state, evidence IDs and events.
Missing truth becomes JSON null. Treat files as private. Session and artifact
references remain on disk after close. The reader checks the envelope and
returns inert JSON data. It does not authenticate, deserialize Lisp or
restore handles. Reopen the task and verify current evidence before reuse.
No background persistence or retention policy is enabled.
