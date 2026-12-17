## Context

Static GLB previews share checked streams with the editor scene loader. OBJ faces need validation before conversion into owned positions and indices.

## Decisions

Use one local-space mesh per view, fixed framing, explicit draw budgets and a reusable CPU depth buffer. Bind a sibling clip by basename. Sample the same fixed-point root channels as the engine. Pause on focus loss.

## Risks / Trade-offs

Clip and mesh size limits exclude heavy assets. Unsupported materials, bones and embedded animation require separate authoring paths.
