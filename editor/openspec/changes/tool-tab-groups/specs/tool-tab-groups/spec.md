## ADDED Requirements

### Requirement: Independent tool tabs

The editor SHALL allow a user to split, merge and reorder the five built-in tools within the split workspace while keeping each tool in exactly one group.

#### Scenario: Separate resources and logs
- **WHEN** a user drags Console to the bottom edge of Inspector and activates Project in the original group
- **THEN** both tools receive pointer input in their respective rectangles and only the focused search box receives typing

#### Scenario: Reorder or cancel
- **WHEN** a tab is dragged over another group's title strip
- **THEN** a marker identifies the insertion slot and Escape discards the candidate without changing the saved selection

#### Scenario: Move a group
- **WHEN** the user holds Shift at drag start and releases on a valid edge
- **THEN** the group moves together and preserves its order

### Requirement: Restore and inspect grouped layouts

The editor SHALL persist groups in the user layout profile and expose visible groups in debug snapshots without modifying the project.

#### Scenario: Load grouped profile
- **WHEN** a user opens a canonical BEL7 profile on a client large enough for the saved groups
- **THEN** each group restores its order and active tab and the diagnostic snapshot associates the active tool with its group rectangle

#### Scenario: Retain compatibility
- **WHEN** a prior profile has only the original five leaves and default tool order
- **THEN** it continues to load without requiring a BEL7 migration
