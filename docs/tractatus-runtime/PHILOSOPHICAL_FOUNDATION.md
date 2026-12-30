# A picture can be wrong

A plausible account of a software module may disagree with the module itself.
The useful part of the *Tractatus* for an agent is the discipline of saying
what would make an account true, how its parts correspond to the world and
where the account stops.

The references below follow the German text in the
[parallel edition of the *Tractatus Logico-Philosophicus*](https://courses.umass.edu/klement/tlp/tlp.html).
The examples are our interpretations. Wittgenstein did not propose an agent
protocol, database schema or treatment of missing measurements.

## 1 · Welt

**1, 1.1, 1.11, 1.12, 1.13** shift attention from an inventory of things to
the facts that obtain, their totality and their location in logical space.
Listing a module and an interface leaves open whether the module exports
the interface. A world therefore records relations at a particular source
revision. A task has partial access to the world. Absence of an entry cannot
justify a negative assertion. This open-world evidence policy is a practical
departure from describing the totality of facts.

## 2 · Tatsache, Gegenstand, Sachverhalt

**2 and 2.01** distinguish what obtains from possible combinations of
objects. **2.0141** motivates recording how an object can enter a combination.
A relation signature admits `(fact exports module api)` and rejects the
reversed arguments. **2.04 and 2.06** guide the distinction between the
actual distribution of states of affairs and the possibilities available.
A confirmed absence is as informative as a confirmed presence.

**2.12 and 2.1514** motivate explicit correspondence. In the sample, `module`
corresponds to a full buffer identified by a digest. The `api` object denotes
one particular definition name. **2.222 and 2.223** make comparison with
reality essential. A well-formed specification can describe a missing API.
The verifier must inspect the text. A protocol for trusting the verifier is
an engineering addition.

## 3 · Gedanke and logisches Bild

**3 and 3.01** connect thought, logical pictures and what is thinkable.
**3.12, 3.2 and 3.3** motivate separating a sign from its use in projection,
making its parts identifiable and interpreting a name in context. An agent
can request just `ready`. Its meaning travels with the source, version,
formula and dependencies. The printed name alone cannot identify a result.
Our finite, copyable pictures describe a task view. They make no claim to
encode the inner thought processes of a model.

## 4 · Satz

**4, 4.001, 4.01** suggest a language of propositions depicting possible
situations. **4.024** motivates knowing the conditions for truth before
knowing the outcome. **4.0311** informs the arrangement of names in typed
relations. **4.05** motivates checking the picture against reality.

For example, `checked` means both a balance test and an API check pass.
The definition remains intelligible while neither has run. Recording a goal
expresses interest in an outcome. It contributes no evidence toward it.

## 5 · Wahrheitsfunktionen

**5, 5.01, 5.1 and 5.101** motivate elementary arguments, assignments of
truth possibilities and tabulation of compound functions. A complete row
contains only true and false. The runtime has a separate policy for deciding
whether it can supply that row. Disagreement, silence and obsolete evidence
all withhold an assignment for different reasons. They do not add columns
of new logical truth values.

## 6 · Allgemeine Satzform

Read **6 and 6.001** with **5.502 and 5.51** in the
[original text and translations](https://courses.umass.edu/klement/tlp/tlp.html).
The general form is often written `[p̄, ξ̄, N(ξ̄)]`. Starting from elementary
propositions, repeated joint negation generates further truth functions.
The implementation takes a finite nonempty list at each application.

| Conventional expression | Equivalent construction |
|---|---|
| `(not p)` | `(N p)` |
| `(or p q)` | `(N (N p q))` |
| `(and p q)` | `(N (N p) (N q))` |
| `(implies p q)` | `(N (N (N p) q))` |

**6.1** concerns the tautological character of propositions of logic.
The truth table of `(or p (not p))` holds under every valuation and tells
us nothing about the presence of an API. The evidence gate conservatively
requires every input even for this expression. The runtime has no facility
for quantification over a domain or the full generality of the original
philosophical construction.

## 7 · Grenzen der Sprache

**5.6 and 7** invite a limit on what can responsibly be expressed.
An undeclared proposition is outside this skill. A declared proposition
may lack an observation, a trustworthy observer or current evidence.
The appropriate response names the missing condition. In particular,
`ready` is a deliberately narrow teaching example. It says nothing about
signing, platform coverage, regressions or permission to ship.

Decimal headings explain ideas and give the reader a stable route through
them. The example borrows their shape for browsing. Its label `6.1` does
not interpret the book's 6.1 as a software release rule. Only formula
references and evidence IDs establish dependency edges. See the
[knowledge model](KNOWLEDGE_MODEL.md) for the modern additions.
