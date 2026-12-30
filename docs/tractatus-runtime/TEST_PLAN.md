# Verification and measurement

## Reproduce in Romacs

Use an initialized editor with this configuration. The test files must be
loaded by absolute path because the configuration directory is intentionally
absent from `load-path`. The following form runs only the relevant ERT tests
and reports unexpected results.

```elisp
(progn
  (require 'ert)
  (dolist (file '("tests/agent-plan-tests.el" "tests/agent-runtime-tests.el"
                  "tests/agent-logic-tests.el" "tests/agent-runtime-tree-tests.el"
                  "tests/agent-runtime-work-tests.el"))
    (load (expand-file-name file fatfingererr/config-directory) nil t t))
  (let ((count 0) failed)
    (dolist (test (ert-select-tests "^\\(ffw-\\|ffl-\\|plan4-\\|rr-local-\\)" t))
      (let ((result (ert-run-test test)))
        (if (ert-test-passed-p result)
            (setq count (1+ count))
          (push (ert-test-name test) failed))))
    (list :passed count :failed failed)))
```

The standalone [Elisp analysis suite](../../tests/agent-elisp-tests.el)
runs its assertions on load. Evaluate its one trusted top-level form to
see the returned count.

```elisp
(with-temp-buffer
  (insert-file-contents
   (expand-file-name "tests/agent-elisp-tests.el" fatfingererr/config-directory))
  (goto-char (point-min))
  (eval (read (current-buffer)) t))
```

Never use this test-file loading pattern on a supplied formula or archive.

## Results on the live Windows Romacs image

The interactive runtime executed **45 ERT tests** successfully, including
11 logic cases, four tree cases, 21 attribution and report cases, six plan cases
and three runtime cases. The separate existing
AST suite passed **49 checks**. The runnable [lifecycle example](AGENT_LIFECYCLE.md)
returned `ready` true with evidence IDs `parse` and `api`. These are live
source-load checks. The tests did not restart the user's editor or exercise
a signed Windows build, another operating system or GNU Emacs byte compilation.

| New ERT case | Invariant exercised |
|---|---|
| `ffl-macro-and-types` | Quoted expansion, closed signatures, unique facts, backward dependencies and rejected calls |
| `ffl-truth-tables` | All four binary N assignments, conventional connective equivalences, malformed formulas and valuation errors |
| `ffl-epistemic-and-replay` | Unknown, hypotheses, observation, agreement, conflict, incremental visit set, exact retry and changed payload |
| `ffl-isolation-and-reuse` | Interleaved tasks, role ownership, detached copies, negative decisions and revocation |
| `ffl-handoff-fences-and-cancellation` | Replacement, wrong source, wrong revision, changed issuer probe, late delivery and cancelled plan |
| `ffl-advance-cancel-and-workers` | Retired worker aliases and handles, transitive stale state, history and reused task names |
| `ffl-reload-and-pin` | Idempotent reload, missing skill, forbidden downgrade and pinned active schema |
| `ffl-verify-incomplete-source` | Broken syntax or changed content leaves an API observation unresolved |
| `ffl-demo-and-views` | Real source copy, second task, changed definition, four invariant selections, expired view and cleanup |
| `ffl-inert-history` | Key validation, exclusive write, two generations, read after close and no revival |
| `ffl-usage-scope` | Synthetic cumulative snapshots select the latest value. Missing output stays unknown. |
| `ffl-tree-empty-and-keys` | Empty registries, key precedence, distinct N tables, explicit skill load and stable navigation |
| `ffl-tree-projections-and-expiry` | History, current evidence, unique paths and stale selection fallback |
| `ffl-tree-observation-is-passive` | No probe during refresh, no publication contents and source check before task entry |
| `ffl-tree-lazy-index` | Deferred namespace expansion, bounded pages and complete coverage of sample names |
| `ffw-scope` | Exclude configuration sources, the example and unattributed operations |
| `ffw-macro-lifetime` | One semantic macro identity across two distinct callers |
| `ffw-cross-agent-plan` | Simulated agent handoff, model and turn grouping, independent worker expansion and commit |
| `ffw-typed-claims` | Typed definition labels, inference, duplicate event suppression and evidence privacy |
| `ffw-decision-evidence-chapters` | A decision moves from unknown to inferred to conflicting, with one current row per generation and the original evidence history intact |
| `ffw-eval-filter` | Actual Romacs evaluator with a fixture caller, failed operations and successful binding change |
| `ffw-history-boundaries` | Exclude truncated inputs, keep model boundaries and aggregate tool outcomes without payloads |
| `ffw-evaluation-boundaries` | Nested IDs, one outcome per call, quit, propagation, exclusions and separate retention |
| `ffw-syntax-vs-execution` | Quoted forms, indirect calls, skipped branches, truncated scans and a failed Git probe |
| `ffw-wrapper-history` | Literal wrapper loops, alias replacement, unknown tool outcomes and missing models |
| `ffw-project-files-handoff` | Two fixture sessions, unique reuse, disk edits, unsaved changes and stale releases |
| `ffw-project-git-state` | Rename source, untracked entry, conflict, staged and unstaged flags and invalidation |
| `ffw-project-measure` | Verified equal answers, separate usage labels, retries and unknown fields |
| `ffw-passive-activity` | Temporary Lisp remains visible without invented definitions or refresh events |
| `ffw-domain-runtime` | One rule and one workflow, two fixture sessions, project boundaries, call aggregation, retirement and retention |
| `ffw-domain-roles` | All seven chapters, collisions, invalid role, missing purpose and skill discovery |
| `ffw-domain-evaluator` | The real evaluator with fixture callers, one definition and ten calls grouped in a single evaluation |
| `ffw-domain-no-plumbing` | Generic helpers, reports and publications stay outside both business projections |
| `ffw-domain-nested-paths` | Shared ancestors, separate generations, literal slashes, unique paths and persistent folds in the domain tree |
| `ffw-domain-project-filter` | Exact roots with a shared basename, definition face, plain chapter headings, key bindings, view changes and filter reset |
| `ffw-project-diagnostics` | Project filtering covers both live evaluations and retained history counts |

The [logic tests](../../tests/agent-logic-tests.el) and
[tree tests](../../tests/agent-runtime-tree-tests.el) dynamically isolate task,
skill, publication and plan tables. They disable ordinary runtime logging.
Temporary archive and usage fixtures are removed by cleanup forms.
The companion plan tests cover selectors, reducers, stale data, worker
aliases and name conflicts. The runtime tests cover input validation,
metadata-only logging and stale publication writers.

## What the demonstration measures

Run `(fatfingererr/logic-demo)`. The expected sequence is `true → stale →
false`. The private text initially passes both checks. Renaming the
definition preserves syntactic balance but removes the recognized API.
The original task has two events in its final generation and 26 total
claim visits. Each generation visits five claims on initialization and
four on each of two observations. The separate reader performs five
initial visits and one verified fetch. A detached copy does not create
additional events.

One live sample measured roughly **0.25 ms** inside successful recording
calls across both generations. This excludes reading the source, AST
analysis, planning, UI, network and model work. The counter uses wall
clock differences. It is a diagnostic sample with no speed claim.
With unrestricted print depth and length, `string-bytes` of the
`prin1-to-string` output measured 787 bytes for the complete final picture,
318 for just `ready` and 39 for the publication handle. Serial lengths
and print settings can change these sizes.

## Measuring model use

```elisp
;; Keep the demo open for this query, then release it.
(let* ((r (fatfingererr/logic-demo t)) (h (plist-get r :task)))
  (unwind-protect
      (fatfingererr/logic-measure 'logic-demo)
    (fatfingererr/logic-close h)))
```

`logic-measure` runs the registered `logic-stats` report and optionally
calls `fatfingererr/ai-usage-summary` with a second argument supplied to
`logic-measure`, the run ID. Metadata logging follows `runtime-log`.
Events count only the current generation. Visits, successful reuse and
recording time accumulate across revisions. Names are suitable for a
current dashboard. Retain the ticket when recording an experiment.

The demo uses scripted roles. It starts no model requests. With no attributed
run, `:tokens` is nil. The live coding session also includes research and
implementation and cannot measure the demo's token savings. The fixture
uses two hypothetical Codex snapshots of 12 and 34 input tokens. The
expected answer is 34.

For a paired model experiment, use fresh separate provider sessions and
run IDs for each agent. Match prompts, model, reasoning effort, source,
checks and expected decisions. Randomize arm order and report cold setup
separately. Count planner, worker and repair turns. Compare full-context
handoffs against validated handles. Use the last cumulative Codex snapshot
per fresh thread or sum Claude turns. Preserve missing fields as unknown.
Report input, cached input, cache creation, output and reasoning as separate
provider fields. Avoid adding overlapping categories. Report error rates,
tool calls, bytes, local cost and reuse alongside tokens. Require equal
decisions and revision safety before claiming any advantage.

Remaining test boundaries include live provider queues and retries,
hostile external inputs, genuine simultaneous processes, cancellation of
external commands, physical keyboard interaction and restart recovery.
The test suite simulates delivery order inside one cooperating editor.

For each external root, run `(fatfingererr/project-measure 'project-files root)`
or substitute `project-git`. Each sample includes one local report and its
freshness check. The second call requires the first handle. A warm first
call stays labeled `hit`. Bytes refer to the printed report including its
metadata. Supply two optional lists of distinct recorded run IDs for cold
and repeat provider measurements. Verify provider, model, source and task
equivalence independently. Without labels, usage remains `:unknown`.
