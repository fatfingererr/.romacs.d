---
name: manage-romacs-plan
description: Manages ordered work across agents in one Romacs instance. Use for selective handoffs, resuming a plan, or reusing fields from earlier steps.
---

<objective>
Keep the work list and results in the live editor. Send only the current question, its required values and the local operation contract.
</objective>

<quick_start>
Create a plan once. Capture an immutable source revision or read the current buffer tick from a fixed buffer in the source function.

```elisp
(setq demo-h
      (fatfingererr/plan-start
       'demo (lambda () "fixture-v1")
       '((1 "Count values and sum them" nil
            (lambda (x) (and (= (length x) 2) (cl-every #'integerp x))) t)
         (2 "Double the sum" ((1 1))
            (lambda (x) (and (= (length x) 1) (integerp (car x))))))))
(defmacro demo-each (body) `(dolist (amount '(3 4 5)) ,body))
(fatfingererr/plan-define demo-step demo-h demo-each)
(fatfingererr/plan-next demo-h)
(demo-step 1 (count t) (sum amount))
(fatfingererr/plan-next demo-h)
(demo-step 2 :values (* 2 12))
(fatfingererr/plan-finish demo-h)
```
</quick_start>

<process>
For repeated questions over typed rows, expose one local macro that commits
`(fatfingererr/plan-fold EACH REDUCER...)`. EACH binds fields around its body.
Choose only needed reducers from (sum X), (count TEST), (distinct X), (top K X)
for the smallest key with highest sum and its sum, (groups K X) for sums in
ascending key order. Use integer keys or strings. For scalar work commit a list
of expressions instead. Give workers just the active signature and field names.
Keep short independent questions together when a per-step brief costs more.

Choose fresh task-specific symbols once. Reuse the worker macro with a fresh handle for later runs of the same workflow. Each step holds an ID, question, selectors, pure validator and optional worker boundary. A selector (1 1) sends field 1 of result 1, counting fields from zero. State the field meaning in the question. Keep bulky data in the runtime. Use fatfingererr/runtime-publish and fatfingererr/runtime-fetch with a current source version when sharing large objects.

Give each worker the same editor instance, handle, first plan-next brief and commit signature. Return the computed answer and next brief in one call. A nil next brief ends that assignment. Resume from plan-next in the next session. After an uncertain result recheck state before retrying. Discard stale plans explicitly and rebuild from the source. Do not send whole transcripts or precompute future answers.
</process>

<success_criteria>
All required steps pass their checks, downstream values match the source version and plan-next returns nil. Save requested evidence before plan-finish. Compare measured model inputs including setup and retries. Existing host history can still be counted.
</success_criteria>
