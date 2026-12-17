## Context
Stable IDs are distinct from display names. Scene edits use guarded text revisions and one undo operation per change.

## Goals / Non-Goals
Use the shared native Wang input path, existing searchable commands, stable IDs and revision checks. Do not invent transform parenting or execute project code.

## Decisions
- Route F2 and Rename to the primary visible row, sharing the current name validator and edit buffer with Inspector. Keep direct Inspector clicks there.
- Secondary click on a selected row preserves the set. An unselected row becomes the sole target. Blank Hierarchy offers creation without a stale destructive target.
- Only instantiate cube, plane and pyramid as defined by the scene schema. No implicit save.

## Risks / Trade-offs
Keyboard focus, filtering and native window state need regression tests. Workspace and inline input belong to the integration lane; source/structure, context toolbar and native tests are separate lanes.
