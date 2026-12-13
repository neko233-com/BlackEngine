## ADDED Requirements
### Requirement: Consistent workspace input
The editor SHALL route interactions to the intended viewport or panel, with dismissible menus, resizable split columns and reversible changes.
#### Scenario: Resizing the middle columns
- **WHEN** the user drags between Hierarchy and Project then recalls the saved split layout
- **THEN** the restored ratio is clamped to both panel minima without changing Scene or project data
#### Scenario: Navigation and preview
- **WHEN** users change the Scene orientation or adjust Game controls
- **THEN** view-only changes do not modify authored transforms or change the project camera
#### Scenario: Inspector
- **WHEN** a material edit is canceled or committed
- **THEN** cancellation leaves the source intact and a committed change can be undone
#### Scenario: Menu navigation
- **WHEN** users switch between open top-level menus or press Escape
- **THEN** input does not activate objects in the underlying viewport
