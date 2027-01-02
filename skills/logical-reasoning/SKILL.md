---
name: logical-reasoning
description: Check decisions against versioned evidence in Romacs. Use for data analysis, audits, simulations, scenario comparisons, recommendations, release checks and revalidation.
---

<objective>
Model the decision in the project session. Read domain-logic for executable
rules. Record only claims that affect the work. A lookup or isolated arithmetic
operation can stay local. Respect requests that prohibit runtime writes.
</objective>

<process>
1. Before analysis, name the goal, alternatives and observations that could
   change it. Check (my/skill-index) and (my/runtime-index)
   for compatible operations. Reuse a matching contract or declare one with
   my/def-logic-skill. Use a project prefix, explicit types and
   capabilities, unique display numbers and backward dependencies. Declare
   formulas as data. Never evaluate source text as a formula.
2. Pin the actual input after generation or cleaning. Include policy and
   assumptions in the revision. For mutable inputs pass a trusted synchronous
   probe that recomputes the revision from the same sources. Keep paths,
   private records and large payloads out of labels. Open a fresh task with
   logic-open. Use an existing ticket only for an explicit continuation.
3. Join with the real my/runtime-session. One agent can hold a
   single role with multiple capabilities. With multiple agents use distinct
   roles and leases. Never synthesize callers. Use logic-plan and plan-next
   for work that needs coordination.
4. Execute the domain operations against the snapshot. For each elementary
   claim record a short evidence reference and a unique event ID. Reuse IDs
   only for identical retries. Use confirmed for a checked result, observation
   for a reading and hypothesis for an assumption. Leave missing evidence
   unknown. A false result needs evidence too. Only confirmations settle truth.
5. Inspect the relevant goals with logic-picture. Check dependencies and
   logic-evidence for surprises. Compare the report with the actual values
   and units used. Report the decision, scope, revision and gaps concisely.
   A simulated advantage cannot establish a causal effect.
</process>

<example>
Adapt this pattern to the project and its real checks. Here src is a source
ID, rev the verified revision and probe the live revision reader. The compact
inputs cost, sales, rate and delta come from the same snapshot. Check that
the inputs are known and comparable first. Replace the predicate with the
project operation verified by skill-ref. Choose a fresh task name per run.

```elisp
(my/def-logic-skill shop-offers 1
  ((offer promotion) (control promotion) (cap policy))
  ((fits (promotion policy) check) (beats (promotion promotion) check))
  ((analyst check publish))
  ((affordable "2.1" (fact fits offer cap))
   (better "2.2" (fact beats offer control))
   (candidate "5.1" (and affordable better)))
  (candidate))

(let* ((sid (or my/runtime-session (user-error "No project session")))
       (h (my/logic-open 'shop-offers 'shop-review src rev probe))
       (a (my/logic-join h 'analyst sid))
       (ok (funcall budget-p cost sales rate)))
  (my/logic-record a "cost" 'affordable 'confirmed
                             (if ok 'true 'false) "scenario totals vs policy cap")
  (my/logic-record a "gain" 'better 'confirmed
                             (if (> delta 0) 'true 'false) "contribution vs control")
  (list h (plist-get (my/logic-picture a 'candidate) :claims)))
```

For several scenarios, declare distinct objects and claims. Use the same
verified rule across them. For a release check, inspect the bundled contract
with (my/logic-skill 'logical-reasoning) and use
my/logic-check-v1 on the full matching Elisp buffer.
</example>

<lifecycle>
Keep the ticket and lease local. A publisher can share settled claims via
logic-publish and a reader can validate the handle with logic-reuse. Check
editor, project, task generation, source, revision, role and contract version.
On input change use logic-advance, rejoin and recheck. Keep a requested live
review or handoff available. Call logic-close on cancellation or completion
after handoffs finish. Archiving is explicit and may retain session IDs.
After restart, (my/logic-resume key) reads the last archived checklist.
Use :revalidate to identify conclusions to check again and :pending for
open claims. Open a new task with the current source revision and obtain
a new lease before recording fresh evidence.
</lifecycle>
