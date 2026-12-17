## ADDED Requirements
### Requirement: Local hierarchy and world transforms
The editor SHALL resolve validated preorder parent links before drawing or picking, preserving source-local Inspector values.
#### Scenario: Parent edit
- **WHEN** the parent is moved or rotated
- **THEN** the child follows without changing its local tokens, and the cooker uses the same world pose
#### Scenario: Invalid ancestry
- **WHEN** an edit would introduce a cycle, orphan, disjoint subtree, incompatible actor, spin or shear
- **THEN** it is rejected without a history entry
#### Scenario: World grid alignment
- **WHEN** Push to Grid or a gizmo moves a parent and descendant together
- **THEN** the highest selected ancestor moves in world space, converted back to local, and its descendants keep their local values; invalid results reject the entire gesture
### Requirement: Direct reparenting
Hierarchy SHALL move a single subtree without changing its world pose and retain undo and redo.
#### Scenario: Attach and detach
- **WHEN** an object is dragged to another row center or the scene header
- **THEN** it becomes the last child or last root respectively, stays selected and round-trips through save
#### Scenario: Ordinary reorder
- **WHEN** dropped near a row edge in a flat scene
- **THEN** original gap semantics are retained
#### Scenario: Sibling moves in a tree
- **WHEN** a sibling gap, keyboard nudge, cut/paste or first/last sibling operation moves a parent
- **THEN** its entire subtree moves once, even if collapsed, without changing local tokens, crossing parents or renumbering IDs
