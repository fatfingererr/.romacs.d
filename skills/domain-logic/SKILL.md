---
name: domain-logic
description: Model business decisions, simulations, data analysis and validation in Romacs. Share typed rules and projections across agents and pair evidence-backed decisions with logical-reasoning.
---

<objective>
Make the project's logic executable in the shared editor. Use the operation
to answer the actual question. Skip this for tool plumbing, simple lookups
and tasks that prohibit creating bindings.
</objective>

<scope>
For one reusable calculation, use the operation process below. For a decision
based on records or changing assumptions, also read
(fatfingererr/agent-skill 'logical-reasoning) before implementation. Examples
include segmenting customers to choose an offer, reconciling a ledger, testing
a stress scenario and deciding whether a release qualifies. Infer this need
from the deliverable even when the user mentions only a report or a script.

Identify the inputs, alternatives, policy, expected output and evidence gaps.
Declare a project-specific logical contract for the material claims. Once the
data exists, open the world at its revision. Keep raw rows local and use small
projections. A scenario assumption is verifiable as a configuration value.
Its real-world effect remains a hypothesis until measured.
</scope>

<process>
1. Identify the rule in the user's terms. For example, decide if a refund
   changes reward eligibility, whether a build qualifies for release or
   which job satisfies a scheduling constraint. Do not invent policy.
2. Call (fatfingererr/skill-index) in the external project session. Each row
   is (NAME GENERATION DEFINER ROLE ARGS PURPOSE). Verify project, editor,
   generation and meaning. Pass fresh inputs, including the policy version
   where relevant. Reuse the exact binding when compatible.
3. When missing, define a project-prefixed operation with the smallest useful
   contract. Use a function for values. Use a macro for new syntax, binding
   or conditional evaluation. Never replace a binding. Use a fresh name for
   changed semantics. Keep parameter names short and distinct.
4. Run the operations on the real inputs of each material alternative and
   use their outputs in the decision. Check a boundary or counterexample
   separately. If a script generates or aggregates data, feed its checked
   summaries to Lisp for validation, ranking and selection. Keep one source
   of policy. Avoid a second independent implementation unless cross-checking.
5. For evidence-backed decisions, record the checks via logic-record and
   inspect logic-picture. Reconcile the proposed answer with its goals and
   explain unresolved claims. A boundary test alone cannot establish a
   recommendation. If the runtime is unavailable, report the gap honestly.
6. For a handoff pass the name, generation and required inputs. Verify the
   same editor, project and generation before reuse. Keep working data local.
</process>

<roles>
Choose by domain meaning. A role describes behavior. To verify a claim,
use logical-reasoning and supply independent evidence.

1. World — defworld, defstate
2. Facts — defobject, defrelation, deffact, defobserver
3. Logical picture — defpicture, defprojection
4. Proposition — defproposition, defhypothesis, defconstraint
5. Truth functions — defrule, defvalidator, definvariant
6. General form — defaction, defgoal, defworkflow
7. Limits — deflimit, defcapability
</roles>

<example>
For a policy based on net spend, define the missing operations once.
The following example uses integer cents and an inclusive threshold.

```elisp
(fatfingererr/define-skill-function shop-eligible-p defrule (gross refund floor-cents)
  "Qualify when net spend reaches the reward threshold"
  (>= (- gross refund) floor-cents))

(fatfingererr/define-skill-macro shop-when-eligible defworkflow (gross refund threshold &rest body)
  "Run the reward calculation only for qualifying orders"
  `(when (shop-eligible-p ,gross ,refund ,threshold) ,@body))

(list (shop-when-eligible 1200 200 1000 'eligible)
      (shop-eligible-p 1200 201 1000))
;; => (eligible nil)
```

Get the actual generation with (fatfingererr/skill-index 'shop-eligible-p).
Use (fatfingererr/skill-ref 'shop-eligible-p generation) before invoking
a handed-off name. The check returns the verified symbol or signals an error.
</example>

<limits>
Use a single public purpose line up to 120 characters. Keep secrets,
private paths, payloads and live data out of names, purposes and code.
Do not turn history, shell commands or generic file queries into rules.
Do not fabricate examples in a live project or create definitions to fill
a tree. Macro expansion alone cannot prove a result. Respect permissions.
</limits>
