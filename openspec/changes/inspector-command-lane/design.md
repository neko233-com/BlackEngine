## Context
Expose optional project commands alongside Inspector fields.
## Goals / Non-Goals
Allow a project-defined inspector placement on the existing registered toolbar, not an automatic script hook.
## Decisions
Preserve the strict parser and action allowlist. Only accept the exact placement token inspector.
## Risks / Trade-offs
Reject unsupported assets explicitly. No change to existing project files.
