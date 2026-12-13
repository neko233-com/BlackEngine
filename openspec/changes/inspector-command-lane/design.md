## Context
Expose optional project commands alongside Inspector fields.
## Goals / Non-Goals
Allow a project-defined inspector placement on the existing registered toolbar, not an automatic script hook.
## Decisions
Show only complete buttons in spare space in object Inspector. Preserve the Tools fallback, hidden-command rules and confirmation flow.
## Risks / Trade-offs
Reject unsupported assets explicitly. No change to existing project files.
