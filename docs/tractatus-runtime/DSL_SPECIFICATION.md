# Logical skill DSL, version 1

## One declaration

The persistent contract is trusted Elisp stored next to the natural-language
guide. The declaration takes literal data. Each task supplies its own source,
revision, role bindings and evidence.

```elisp
(fatfingererr/define-logical-skill logical-reasoning 1
  ((module elisp-file) (api interface))
  ((balanced (elisp-file) test) (exports (elisp-file interface) review))
  ((a test) (b review) (c publish))
  ((syntax "2.04" (fact balanced module))
   (surface "2.06" (fact exports module api))
   (checked "5.01" (and syntax surface))
   (blocked "5.1" (N checked))
   (ready "6.1" (not blocked)))
  (ready))
```

The [actual skill](../../skills/logical-reasoning/skill.el) also provides
`fatfingererr/logic-check-module-v1`. It binds `module` to the full buffer
identified by the task digest and `api` to `fatfingererr/plan-commit`.
The core treats object names as ground terms. Adding a different API
requires a different contract or version with a matching verifier.

## Grammar

```text
declaration = (fatfingererr/define-logical-skill name version
               (object+) (relation+) (role+) (claim+) (goal+))
object      = (id sort)
relation    = (id (sort+) capability)
role        = (id capability+)
claim       = (id decimal term)
term        = (fact relation-id object-id+) | formula
formula     = earlier-id | (not formula) | (N formula+)
            | (and formula+) | (or formula+)
            | (implies formula formula) | (iff formula formula)
goal        = claim-id
decimal     = string matching [1-7](\.[0-9]+)?
```

* Names, IDs, sorts and capabilities are non-keyword symbols excluding
  `nil` and `t`. Use ordinary interned names in persistent files. Each
  declaration group has unique IDs. Objects and claims have separate scopes.
* Versions are positive integers. Each relation argument sort must occur in
  the object table. Each required capability must occur on some role.
  Only the special capability `publish` permits publication or archival.
* A ground fact matches its ordered signature exactly. Two IDs cannot name
  the same ground fact. A formula can only reference earlier claims. This
  prohibits forward references and cycles. A goal must exist.
* Decimal strings are unique within a skill. `"5.1"` and `"5.10"` retain
  distinct positions. Dependency order comes from declarations.
* Variadic connectives accept 1 to 64 arguments. The root has depth zero,
  maximum depth 32. Tables allow at most eight distinct variables. Use
  small acyclic data trees and bounded trusted inputs. These checks do
  not impose a global memory or CPU quota.

## Expansion and installation

```elisp
(macroexpand
 '(fatfingererr/define-logical-skill sample 1
    ((o file)) ((exists (file) see)) ((r see publish))
    ((p "2" (fact exists o))) (p)))
;; => (fatfingererr/logic-register 'sample '1 '((o file))
;;       '((exists (file) see)) '((r see publish))
;;       '((p "2" (fact exists o))) '(p))
```

Expansion has no registration side effect. Evaluating the trusted expansion
validates the entire declaration, computes unique direct dependencies and
installs a private copy. The return value is the skill name. Changed data
requires a strictly higher version. An identical install is idempotent.
A task retains its original contract until closed, even after an upgrade.

`(fatfingererr/logic-skill 'logical-reasoning)` returns a detached plist with
`:name :version :objects :relations :agents :claims :goals :deps`. A missing
entry triggers an explicit file lookup in `ffl--files`. Supplying `t` as
the second argument reloads the file in a temporary registry and checks
against the prior definition before installation. Missing or invalid
definitions leave the previous registry entry intact. Elisp file side
effects such as function definitions cannot be rolled back. Keep each
file small, audited and version its verifier functions.

To add a skill, add its guide to the named selection in `agent-context.el`,
add the reviewed executable path to `ffl--files`, load the definition and
test new and old tickets. Markdown alone never executes. No user-provided
path is passed to `load`. Programmatically registered specifications remain
available in the current image without a file.

## Derived concepts

| Concept | Representation |
|---|---|
| Logical space and possible states | Typed objects, signatures, legal ground atoms and complete assignments |
| World and context | `logic-open` plus current generation and role leases |
| Hypothesis, observation, attestation | `logic-record` event kind, boolean sign and evidence reference |
| Rule | Named formula over earlier inputs |
| Constraint or invariant | A claim such as `(implies reviewed tested)` inspected after each change. Enforcement belongs to the planner. |
| Goal | Named claim in the final list. Publishing a false goal is permitted. |
| Observer and validator | Explicit, trusted versioned procedure and plan result check |
| Action, workflow and handoff | Existing plan steps and runtime publications, with authorization outside the DSL |

## Formula API and trust

```elisp
(fatfingererr/logic-eval '(implies a b) '((a . true) (b . false)))
;; => false
(fatfingererr/logic-table '(N a b))
;; => ((a b result) ((false false true) (false true false)
;;                   (true false false) (true true false)))
```

Every referenced variable must have exactly one Boolean assignment.
`logic-table` orders variables by first appearance and rows from all false
to all true. A name in a table is a free propositional input. A name in a
task resolves against its pinned declaration.

Never call `read`, `eval`, `macroexpand` or a function named by external
formula text. The evaluator accepts structured data and dispatches on a
closed operator set. No quantified variables, temporal or modal operators,
recursive rules, external theorem provers or action expressions are part
of this fragment.
