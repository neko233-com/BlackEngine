## ADDED Requirements

### Requirement: Reusable workspace sizes
The Editor SHALL support searchable presets and three independent snapshots of the Hierarchy width, Inspector width and bottom panel height per user and project.

#### Scenario: Switch monitors
- **WHEN** a saved workspace opens at another client size
- **THEN** scale requested sizes relative to their original reference with existing minimums and without accumulating rounding errors

#### Scenario: Reset without deleting snapshots
- **WHEN** the user restores the default layout
- **THEN** restore adaptive sizing without modifying the saved slots, scene, selection or document history

#### Scenario: Preferences unavailable
- **WHEN** data is invalid or cannot be stored
- **THEN** read invalid data as default, and keep unsaved layout changes in memory with visible feedback on failed saves

#### Scenario: Concurrent editors
- **WHEN** two instances try to replace the same saved version
- **THEN** compare and replace under one project lock and never discard the first writer's new slots

#### Scenario: Two docked players
- **WHEN** the user opens the layout picker over two running Game panes and selects a different layout
- **THEN** hide child windows while the menu is open, then resize and show the same two native windows and processes

### Requirement: Captured divider input
A splitter SHALL preserve its initial grab offset and commit only from a valid release message.

#### Scenario: Interrupted drag
- **WHEN** Escape, loss of capture, focus loss or a client resize interrupts a drag
- **THEN** cancel the preview without persisting the gesture

#### Scenario: Divider hover
- **WHEN** the pointer passes over an available divider
- **THEN** indicate the resize direction with the system cursor, excluding modal and covered controls

#### Scenario: Release beyond the viewport
- **WHEN** the captured pointer is released outside the window
- **THEN** use its signed client coordinates and constrain the result to usable pane sizes
