## ADDED Requirements
### Requirement: Material membership
Inspector SHALL provide explicit removal and reattachment of a 3D mesh's Material without removing the node or referenced assets.
#### Scenario: Remove
- **WHEN** an editable mesh selection uses the Material header button or component menu removal command
- **THEN** a single undoable scene edit removes rgb/layer/spin/tint and writes material:false; neutral rendering and absence survive save and reopen, even on ID 1
#### Scenario: Add
- **WHEN** an artist adds Material to a selection containing detached meshes
- **THEN** only detached meshes receive white, layer zero and both flags false with no absence marker
#### Scenario: Reject
- **WHEN** an empty, stale or protected node is targeted
- **THEN** no selected node changes
