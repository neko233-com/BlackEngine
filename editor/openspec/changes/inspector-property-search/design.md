## Context
The native editor uses fixed hit IDs and separate keyboard scopes.

## Goals / Non-Goals
Filter the current object only. Do not search the whole scene or project.

## Decisions
Use one bilingual matching model for visibility and traversal. Keep filter and temporary folds outside the project document. Use the existing edit and save path for matched fields.

## Risks / Trade-offs
Property aliases must track new Inspector rows. Preserve Ctrl+F in other panes and normal Ctrl+3 entry. Test native hits on a disposable project.
