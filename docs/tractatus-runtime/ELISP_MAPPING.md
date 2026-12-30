# Elisp design choices

The [GNU Emacs Lisp Reference Manual](https://www.gnu.org/software/emacs/manual/html_node/elisp/)
provides the language model. The live Romacs image determines which operations
can actually run. The decisions below keep the interpreter small enough to
inspect with the existing Elisp analysis tools.

## 1. Lifetime and identity

The manual chapters on [variables](https://github.com/emacs-mirror/emacs/blob/master/doc/lispref/variables.texi)
and [hash tables](https://github.com/emacs-mirror/emacs/blob/master/doc/lispref/hash.texi)
explain the relevant storage choices.

| Construct | Choice and reason |
|---|---|
| `defvar` | Editor-wide registries and serial. Reloading the library preserves active entries. ERT dynamically binds fresh tables. |
| `defconst` | Fixed allowlist and chapter titles. Treat the contained lists as immutable by convention. |
| `defvar-local` | Selected proposition, page and ticket in one inspector buffer. Changing windows cannot select a task for a worker. |
| Hash tables | `eq` keys for declared skill and task symbols. Use `equal` for strings and structured tickets. A registry lookup alone never grants a write. |
| Plists and alists | Named fields on evidence and pictures, ordered declaration rows and dependency associations. Simple to print and compare for small skills. |
| Symbols and properties | Symbol identity is useful for vocabulary. Attaching task truth to a symbol property would leak across agents. Text properties on buttons belong to the UI. |

## 2. Shape and constraints

`cl-defstruct` defines the private world record with mutable slots. Its
constructor is internal. Consumers get detached lists with copied strings.
Ground objects need only name and nominal sort. Relation argument sorts
must match exactly and each required capability must have an eligible role.

`cl-deftype`, `cl-typep` and `cl-check-type` suit reusable host-language
types. They do not themselves enforce references between declarations,
version progression or argument order. Explicit checks issue domain errors.
EIEIO `defclass` and `cl-defgeneric` / `cl-defmethod` become useful if
independently developed observer backends need dispatch. A fixed input
grammar and one local verifier currently need no class hierarchy.

## 3. Pictures, closures and scope

A quoted S-expression represents a possible proposition. Quasiquotation
can construct a trusted declaration. Do not interpolate untrusted reader
text. The formula tree is distinct from the AST of the program under review.
`fatfingererr/agent-ast` parses the latter, and `agent-select` projects a
bounded view without executing the inspected definitions.

Lexical binding keeps a plan's source closure attached to its original
ticket. Use `let` for independent bindings and `let*` when a binding depends
on the previous one. Short names such as `h` for one ticket and `p` for a
plan work inside a small scope. Avoid globals with ambiguous names. Verify
the owner and revision before following any external handle.

```elisp
(let* ((h (fatfingererr/logic-open 'logical-reasoning 'example "fixture" "r1"))
       (a (fatfingererr/logic-join h 'a "observer")))
  (unwind-protect
      (fatfingererr/logic-picture a 'syntax)
    (fatfingererr/logic-close h)))
```

`cl-labels` supports recursive local visitors as in the AST implementation.
`cl-flet` is appropriate for independent local helpers. `cl-macrolet` makes
syntax local to expansion time. A worker resuming in another turn needs an
explicit plan handle, so a lexical macro cannot hold the durable contract.

## 4. Expansion and validation

See the manual's [macro chapter](https://github.com/emacs-mirror/emacs/blob/master/doc/lispref/macros.texi).
One `defmacro` quotes literal fields and emits a call to a `defun`. Inspect
with `macroexpand`. `macroexpand-all` is useful when auditing nested trusted
macros and can execute expanders. Neither belongs on the formula input path.
`cl-defmacro` and `cl-defun` add destructuring or keyword flexibility that
would obscure the fixed positional grammar here. `defsubst` offers little
benefit to this interpreted prototype. `pcase` handles a finite operator
set. A `pcase-defmacro` is unnecessary until patterns recur across modules.

## 5 and 6. Truth functions

Structural recursion first validates every branch, then interprets complete
assignments. `mapcar` computes all argument values. `and`, `or` and `not`
inside the implementation operate on Lisp booleans. Both symbols `true`
and `false` are non-nil, so the evaluator tests them explicitly with `eq`.
`cl-every` checks complete evidence and `cl-some` checks capability coverage.
A `cl-reduce` fold would need careful unary and empty-input semantics.

Use `funcall` only on trusted revision probes. `apply` formats domain errors.
Operators in a supplied formula never become function designators.
Composition is expressed by nesting or naming previously declared claims.
An extensible backend can later supply audited methods, while a new logical
operator requires changes to both validation and interpretation plus an
exhaustive equivalence test.

## 7. Limits and failure paths

`define-error` and `signal` identify protocol failures. `condition-case`
isolates expected check failures and view errors. `unwind-protect` closes
temporary tasks and removes incomplete archive files. Use `cl-assert` for
development invariants only. Runtime validation must survive any build
settings. A source read error, incomplete AST or invalid lease aborts the
operation. None establishes a false proposition.

The inspector uses a derived `special-mode` and local keymap. See
[UI decisions](EMACS_UI_DESIGN.md) and the manual's
[mode definitions](https://github.com/emacs-mirror/emacs/blob/master/doc/lispref/modes.texi).
