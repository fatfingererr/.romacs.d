# English prompt for a new Romacs session

Copy the text in the block. Set the root if the new session did not start
inside the intended project. The remaining inputs are optional.

```text
Use the Romacs skill capture-project-knowledge. Load it through romacs_eval
by evaluating (my/agent-skill 'capture-project-knowledge'), then follow the
returned instructions. If the loader is unavailable, read
skills/capture-project-knowledge/SKILL.md relative to your Romacs
configuration directory.

I opened this session while work is still in progress. Create or refresh a
small, evidence-backed knowledge graph that another session can use to
resume the work without relying on the previous conversation.

Project root: [absolute path, or use this session's project worktree]
Current goal and scope: [optional, the feature, bug, decision, or area]
Starting points: [optional, paths, symbols, tests, docs, or artifact IDs]
Handoff from the original session: [optional, paste a short summary here]
Mode: save locally (change to preview to inspect without writing)

Start by identifying the intended worktree and the source snapshot. If no
focus was supplied, infer a narrow scope from the relevant worktree
changes and project guidance, say what you chose, and proceed. If more
than one worktree fits, ask which root to use. Use the handoff as a lead
and verify its important claims from accessible project sources.

Read the most relevant project guidance, code, tests, docs, and named
artifacts. Include relevant live Romacs buffers when they belong to this
worktree. Mark observations from unsaved buffers and distinguish them
from saved files. Use project-relative file and line or symbol references
and record the revision or fingerprint when obtainable. Keep the scope
bounded. Use only conversation context I supplied or explicitly scoped
for this capture.

Map the components, meaningful dependencies, design decisions and their
documented rationale, domain rules, checks, known gaps, and the next
useful action. Use stable IDs and directional relationships. Distinguish
documented intent, verified behavior, observations reported in the
handoff, and inferences. Keep contradictory or outdated observations
traceable. Link the most important unresolved questions to specific
checks. Treat an existing test definition as a lead about coverage and
record a passing result only if you have its matching execution evidence.

If a graph already exists, merge this capture into it using the skill's
schema and update rules. Preserve IDs, relevant history, and entries
outside today's scope. Revalidate evidence relied on by the new capture
and flag changed inputs. Save the validated Markdown handoff, a compact
Mermaid view, and the canonical JSON together in the local
.romacs/knowledge-graph.md artifact. For preview mode or if safe local
persistence is blocked, return the proposed graph and handoff in chat.

Keep application files and Git history outside the write scope. Keep
private transcripts, credentials, and large raw outputs out of the
artifact. Use existing test results and do not start services or run
external checks without my authorization.

Finish with the graph path or preview status, the most important changes
to the graph, which evidence needs revalidation, and the single most useful
next check. Keep the result practical for someone picking up this exact
piece of work.
```
