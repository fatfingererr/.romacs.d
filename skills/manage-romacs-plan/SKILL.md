---
name: manage-romacs-plan
description: Manages ordered work across agents in one Romacs instance. Use for selective handoffs, resuming a plan, or reusing fields from earlier steps.
---

<objective>
Keep the work list and results in the live editor. Send only the current question, its required values and the local operation contract.
</objective>

<quick_start>
Keep short names local. Use a fixed source and its current revision or buffer tick.
Here the fixture is immutable. In real work use a verified row macro.

```elisp
(when (fboundp 'demo-each) (user-error "Choose a fresh row macro"))
(defmacro demo-each (body) `(dolist (amt '(3 4 5)) ,body))
(let* ((h (fatfingererr/plan-start
           'demo (lambda () "v1")
           '((1 "Count and sum" nil
                (lambda (xs) (and (= (length xs) 2) (cl-every #'integerp xs))) t)
             (2 "Double the sum" ((1 1))
                (lambda (xs) (and (= (length xs) 1) (integerp (car xs))))))))
       (op (fatfingererr/plan-define nil h demo-each)))
  (list h op (fatfingererr/plan-next h)))
```
</quick_start>

<process>
Check (fatfingererr/runtime-index) before creating a worker. Prefer an existing
read-only report. Pass root and the full expected handle for project-git or
project-files. Replan on a stale source. Use runtime-publish and runtime-fetch
with a fresh revision for other shared snapshots. Keep one-offs local.

Keep the handle with the planner. Pass the same editor instance, returned
macro name, first brief and necessary field names. Never guess an alias.
If the returned name is p7, use `(p7 1 (count t) (sum amt))`.
A nil next brief ends this assignment. Resume with plan-next on the saved
handle. Selector (1 1) supplies field 1 (zero-based) of step 1, the sum.
With that value the next worker calls `(p7 2 :values (* 2 12))`.

Keep local names short and unambiguous. Avoid shadowing fields and special
variables. Use task-specific shared names and check source versions. Keep
large objects in the runtime. Return only requested fields and the next brief.
Reducers also include (distinct X), (top K X) for the smallest key with the
highest sum and its sum, and (groups K X) for sums in key order.
After an uncertain call check plan-next before retrying. Discard stale plans.
Finish releases owned aliases. Get a fresh alias for each new plan.
Separate the domain rule from the worker alias. For repeated decisions read
(fatfingererr/agent-skill 'domain-logic), check (fatfingererr/skill-index)
and define the missing operation once. Pass its project, name and generation.
Workers verify the generation and invoke the operation on fresh inputs.
Expansion alone never confirms a step.
</process>

<success_criteria>
All required steps pass their checks, downstream values match the source version and plan-next returns nil. Save requested evidence before plan-finish. Compare measured model inputs including setup and retries. Existing host history can still be counted.
</success_criteria>
