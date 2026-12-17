## ADDED Requirements
### Requirement: Authored activation
The 3D scene SHALL accept only an optional boolean active, default true. Effective activation is local activation AND effective parent activation.
#### Scenario: Restore activation
- **WHEN** a parent is disabled then enabled
- **THEN** child local flags remain intact, previously enabled children return, and disabled children stay disabled
#### Scenario: Mixed values
- **WHEN** the mixed Inspector checkbox is clicked
- **THEN** all selected IDs become locally active in one undoable transaction preserving unselected source
### Requirement: Activation is not an eye mark
The editor SHALL exclude inactive renderers from Scene geometry and hit tests, Game preview and cooked players while retaining editable Hierarchy rows.
#### Scenario: Reveal
- **WHEN** temporary visibility is enabled or an inactive parent is isolated
- **THEN** its inactive geometry stays absent and does not own a slot label
#### Scenario: Save and build
- **WHEN** the scene is saved and exported
- **THEN** inactive branches remain in the editable source but the packed geometry matches a reference without them
### Requirement: Object menu capacity
Anchored built-in command menus SHALL use available vertical space for object commands, keeping selection, hover and paging synchronized.
#### Scenario: Multi-selection with room
- **WHEN** the 940px-high test window displays the multi-selection context menu
- **THEN** activation, isolation and picking are visible together without scrolling, while project-defined dropdowns keep their own bounded viewport
