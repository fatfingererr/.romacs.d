---
name: plan
description: Turn a research note or engineering request into a verified implementation plan with work packages, dependencies, and acceptance checks. Use for explicit $plan requests and planning work that may benefit from parallel agents.
---

# Implementation planning

1. Read the supplied research and project instructions. Verify the claims that affect the design against current source, tests, and decisions. In Romacs, use query-romacs for live buffers and source inspection. Keep evidence tied to its version and cite concrete paths.
2. Define the target behavior, scope, constraints, and open decisions. Identify shared interfaces, fixtures, and prerequisites before splitting the implementation.
3. If parallel planning is requested and authorized, delegate independent read-only investigations with bounded briefs and required evidence. Use Romacs delegation when it is the active workflow. Read `(my/agent-skill 'manage-romacs-plan)` when coordinating ordered or versioned Romacs handoffs. If delegation is unavailable, perform the investigations directly and record which implementation work can still run in parallel.
4. Assign each work package its own files or interfaces, inputs, output, and acceptance checks. Sequence overlapping edits and shared contracts. Specify where parallel work joins and who verifies the merged behavior. Include migration or rollout only where the change requires it.
5. Deliver an actionable plan with evidence links, dependencies, and the commands or observations that prove completion. Follow the repository's plan location and template when saving a plan. Implement changes only if the user also requests implementation.
