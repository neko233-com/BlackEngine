## ADDED Requirements

### Requirement: Searchable docking
The workspace SHALL offer a searchable list of valid placements using the same constraints as a direct drag.

#### Scenario: Move a tool into a different group
- **WHEN** the user filters to a destination and confirms it
- **THEN** the tool moves to the previewed location exactly once
- **AND** a client resize invalidates the outstanding preview

#### Scenario: Abort a drag after scrolling
- **WHEN** a tool hovers over the overflow arrow and the user cancels after scrolling
- **THEN** the active tab becomes visible again without changing stored bytes or history

### Requirement: Independent layout history
The editor SHALL retain up to 32 completed layout changes in a session and protect external modifications.

#### Scenario: Change direction after undoing
- **WHEN** the user undoes a move and selects a tab
- **THEN** redo remains available until the next structural change
- **AND** neither operation edits the scene

### Requirement: Local divider adjustments
The editor SHALL retain unaffected automatic column sizes during a drag and support a local divider reset without changing scene data or stored layout slots.

#### Scenario: Resize the middle columns
- **WHEN** a user drags the divider between Hierarchy and Project in the default 2 by 3 layout
- **THEN** the Scene and Inspector columns retain their adaptive requests
- **AND** returning to the original pointer position before release leaves the saved layout unchanged

#### Scenario: Restore a separator
- **WHEN** a user double-clicks a divider without dragging
- **THEN** the adjacent preset axes revert to adaptive sizing or the selected custom split returns to equal shares subject to both subtrees' minimum sizes
- **AND** a changed layout adds exactly one layout history entry while an unchanged layout adds none

### Requirement: Responsive variable resolution
The stylesheet SHALL resolve typed aliases and nested fallbacks for each applicable viewport interval.

#### Scenario: An alias changes on a wider display
- **WHEN** a later root declaration overrides a radius at the media threshold
- **THEN** references to that radius resolve to the override only within its interval
- **AND** invalid reference cycles reject the candidate before it replaces the active theme

### Requirement: Scripted layout acceptance
The editor SHALL allow bounded, data-only docking steps to use the same layout event handlers as interactive projects. The recording host SHALL be identified in every report.

#### Scenario: Apply a project layout in two templates
- **WHEN** a scenario moves Project below Hierarchy and Game to the right of Scene
- **THEN** each temporary project reports panel rectangles, cancellation behavior and layout history at every step
- **AND** undo and redo restore the prior and resulting panel placements without changing scene or game data

#### Scenario: Report an invalid placement
- **WHEN** a target is unavailable or a relationship assertion fails
- **THEN** stop the affected scenario, save a frame and return the failed step with a nonzero command exit
- **AND** finish the other configured templates and viewport sizes

### Requirement: Dock along the outer workspace
The editor SHALL support docking a viewport, one tool or a tool group to any feasible outer workspace edge. The gesture and the searchable picker SHALL resolve the same rectangle.

#### Scenario: Span the bottom of a split workspace
- **WHEN** a user drags an inactive Console tab to the bottom workspace guide
- **THEN** Console spans the entire usable width and the previous group keeps its active tab
- **AND** one undo restores the previous arrangement

#### Scenario: Abort a drop
- **WHEN** a drop is infeasible, redundant, cancelled or loses capture
- **THEN** the saved layout and history stay unchanged

### Requirement: Transfer an entire tool strip
The editor SHALL preserve a tool group's order and active tab when moving it or inserting it into another group.

#### Scenario: Insert before a tool and restore
- **WHEN** a group containing Project is inserted before Console
- **THEN** the originating group remains in order, Project stays in Dock and the obsolete split disappears
- **AND** reported rectangles, selected tools and complete tab sequences allow agents to verify cancellation, undo and redo

### Requirement: Review and share one workspace layout
The editor SHALL export only the current layout, reject replacement of existing files and keep a loaded layout separate until the user confirms it.

#### Scenario: Preview a layout from another project
- **WHEN** a local BEL file is selected
- **THEN** a detached review shows the resolved panels and file digest at the current client size
- **AND** cancelling or reloading the preview leaves the live layout, undo stack and documents unchanged

#### Scenario: Confirm a reviewed file
- **WHEN** the file has changed, become unreadable or no longer fits the window
- **THEN** the editor rejects the stale confirmation
- **WHEN** a different, unchanged layout is confirmed
- **THEN** one undo restores the original workspace, including the three local slots and titles

#### Scenario: Reproduce a recorded workspace
- **WHEN** an agent selects the layout from a captured frame for verification
- **THEN** the recording host imports it through the layout menu in isolated 2D and 3D projects
- **AND** each capture supplies a portable file and SHA-256 digest for independent verification

### Requirement: Proportional divider gestures
The editor SHALL allow transient Shift snapping in five percentage point increments of the local usable span, while retaining free dragging, minimum pane sizes and adaptive dimensions on untouched axes.

#### Scenario: Adjust a preset or nested split
- **WHEN** a user drags a divider while holding Shift
- **THEN** its two realized pixel sizes and the first side's rounded percent are visible at the pointer
- **AND** releasing Shift restores unconstrained motion measured from the same grab point
- **AND** releasing the mouse commits a changed size as one undoable layout action

#### Scenario: Inspect an uncommitted divider
- **WHEN** a recorded input plan requests a snapped drag capture
- **THEN** the image and pane rectangles reflect the pending size while the portable layout still reflects the prior committed size
- **AND** cancellation releases capture and leaves persisted layout and both history counts unchanged
