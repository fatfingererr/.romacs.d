# Task and agent lifecycle

## Why task creation is explicit

The inspected Windows client separates session creation, composer intents
and delivery. See the
[submission implementation](https://github.com/fatfingererr/romacs-windows/blob/windows/master/lisp/agents/session/romacs-agent-submit.el)
and the [Windows project](https://github.com/fatfingererr/romacs-windows).
The following signatures were inspected in the live client.

| Entry point | Boundary |
|---|---|
| `romacs-agent-start (cwd &optional prompt title provider options known)` | Starts a session. A session can host several tasks. |
| `romacs-agent-composer-send ()` | User interface intent. A queue or steering operation may follow. |
| `romacs-agent-submit (session-id intent callback)` | A draft has an ID, kind, text and optional attachments. The asynchronous outcome may be accepted, refused or unconfirmed. Accepted may still be queued. |
| `romacs-agent-send (session text &optional delivered valid images messages user)` | A validity predicate can reject stale delivery. A delivery callback still cannot certify a test result. |
| `romacs-agent-resume (session)` | Reattaches a session. Its old task or editor generation may have expired. |

The prototype installs no submission hook. Keep the original draft ID for
a transport retry. Reconcile unconfirmed submissions before issuing another
action. A coalesced queue can contain multiple intents. Editor replay
protection and durable queued text have different lifetimes. Record evidence
only after a worker has observed the pinned source. An event ID identifies
one observation attempt, independent of message and turn IDs.

| Situation | Owner's decision |
|---|---|
| New session | Obtain its real session ID. Join a declared role only when assigned. |
| New task in an existing chat | Allocate a fresh task symbol and snapshot. No inherited evidence. |
| Next user turn | Continue only if the objective, contract and current ticket match. |
| Resume | Validate the complete lease through `logic-picture`. After restart, inspect history and reopen with new credentials. |
| Delegation | Give the worker its own role and concise plan brief. For another objective use another task and an explicit publication. |
| Cancel or late callback | Close the exact ticket, separately cancel external work if authorized, reject late writes. |

## The thirteen steps

1. Read `(fatfingererr/agent-skill 'logical-reasoning)` and inspect `logic-skill`.
2. Select a unique task, source identity and revision. Call `logic-open`.
3. Bind the contract's object names to the intended resource through its verifier.
4. Join a role, query existing events and fetch a compatible publication if available.
5. Project only the claims needed for that role with `logic-picture`.
6. Map the requested outcome to declared goals. Report any unsupported requirement.
7. Attach a plan with `logic-plan`. Use `plan-next` for the current brief.
8. Perform only authorized actions. A plan check validates the shape of a result.
9. Read the resulting source again. Advance before submitting new-version evidence.
10. Verify elementary claims using trusted observers. Record distinct event IDs.
11. Inspect the affected IDs, derived truth and any unresolved dependencies.
12. Publish a settled projection. Preserve historical JSON only on explicit request.
13. Hand off the publication handle with its scope. The reader rechecks it before use.

## Runnable example

Evaluate the complete form after startup with lexical binding. It uses the
file on disk as a fixed fixture. The role strings simulate separate sessions.
For an editable buffer supply a probe that captures the buffer and returns
its current digest. Reject a dead or narrowed buffer.

```elisp
(with-temp-buffer
  (insert-file-contents
   (expand-file-name "lisp/agent-plan.el" fatfingererr/config-directory))
  (let* ((rev (secure-hash 'sha256 (current-buffer)))
         (h (fatfingererr/logic-open 'logical-reasoning 'sample-review
                                      "config/lisp/agent-plan.el" rev)))
    (unwind-protect
        (let* ((a (fatfingererr/logic-join h 'a "test-session"))
               (b (fatfingererr/logic-join h 'b "review-session"))
               (c (fatfingererr/logic-join h 'c "decision-session"))
               (p (fatfingererr/logic-plan
                   h '((1 "Balance" nil consp t) (2 "API" nil consp t)
                       (3 "Decide" ((1 0) (2 0)) consp)))))
          (fatfingererr/plan-commit
           p 1 (list (fatfingererr/logic-check-module-v1 a "parse" 'syntax)))
          (fatfingererr/plan-commit
           p 2 (list (fatfingererr/logic-check-module-v1 b "api" 'surface)))
          (let ((pic (fatfingererr/logic-picture c 'ready)))
            (fatfingererr/plan-commit p 3 (list (plist-get pic :revision)))
            (fatfingererr/logic-publish c)
            pic))
      (fatfingererr/logic-close h))))
```

The example returns a detached picture. Its publication expires during
cleanup. The interactive demo performs a second task's fetch before cleanup.
For asynchronous work keep the ticket with the planner until all workers
finish or the owner cancels. Never infer the current generation by name.

## API contracts

Every abbreviated name below starts with `fatfingererr/logic-`.
Text identifiers are nonblank single-line strings of up to 256 characters.

| Operation | Return and failure behavior |
|---|---|
| `open skill task source revision &optional probe` | Fresh ticket. Rejects active names or a probe mismatch. Probe takes no arguments. |
| `join ticket role session` | Lease. Repeating the same binding succeeds. Neither a role nor a session can be reassigned within a generation. |
| `plan ticket steps` | One attached plan handle. Use existing `fatfingererr/plan-define` for a scoped worker macro when a trusted row iterator exists. |
| `record lease event id kind truth ref` | Affected IDs in dependency order or `duplicate`. The role must have the relation's capability. Kind is `hypothesis`, `observation` or `confirmed`. |
| `picture lease &rest ids`, `evidence lease id` | Detached claims or direct and supporting events. Omitting IDs returns all claims. |
| `publish lease &rest ids`, `reuse lease handle` | A replacement publication handle or a checked detached picture. Default publication contains the goals. |
| `advance ticket revision` | New ticket. Old leases, publications, plan workers and pending briefs expire. |
| `history ticket`, `close ticket` | Previous generations or final release. Both allow a changed source and require the exact ticket. |
| `measure task &optional run-id` | Runtime statistics by task name with optional provider counters for a separate run ID. |

A planner should commit a work step once. Duplicate event handling does not
make an external operation or plan commit idempotent. In a retry inspect the
current plan step and event before acting. Never send the source probe,
worker closure or arbitrary Lisp text through a queue as evidence.
