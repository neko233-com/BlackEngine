## Context
The search result drives both drawing and keyboard traversal. The toolbar already uses bounded Windows handle snapshots.
## Goals / Non-Goals
Allow teams to annotate built-in fields. Do not introduce scripting, arbitrary file paths, new serialized fields, or object-level locks.
## Decisions
At project open, validate one small UTF-8 snapshot on a verified handle; reject the whole set on error. Match a fixed vocabulary against the selected authored node. Apply it to search results before drawing and remove non-writable keys from keyboard order. Multi-selection retains normal behavior.
## Risks / Trade-offs
Read-only applies only to property inputs, not components or scene tools. Reopening is required for configuration changes.
