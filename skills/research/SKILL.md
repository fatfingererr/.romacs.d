---
name: research
description: Research how an existing codebase works and save an evidence-based report. Use when the user invokes $research with a topic or question.
---

Use the text following $research as the research question. Ask for the topic only if it is missing.
Read explicitly referenced files first. Read relevant project guidance, including global and topic-specific notes under `thoughts/skills/` when present. Survey repository files relevant to the question, skipping `.claude/`. Trace entry points, behavior, dependencies, tests, and relevant historical notes. Document the current behavior with file and line references. Mark gaps explicitly and keep recommendations out unless requested.
Save a Traditional Chinese report using Taiwan technical terminology to `thoughts/shared/research/YYYY-MM-DD-description.md` in the project. Include the question, summary, findings, code references, and open questions. Do not edit implementation files. Return the report path.
