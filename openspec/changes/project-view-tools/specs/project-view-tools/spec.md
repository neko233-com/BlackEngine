## ADDED Requirements

### Requirement: Project commands in view headers
The Editor SHALL accept case-sensitive scene and game zones for ordinary toolbar buttons and one-level dropdown parents in BEUI1. Project actions SHALL still require the existing trust checks.

#### Scenario: Split workspace
- **WHEN** both views are displayed with space for project buttons
- **THEN** each header shows only its own project controls in declaration order and registering or opening a menu never executes a child command

#### Scenario: Narrow or hidden view
- **WHEN** a view is hidden or a button would overlap a built-in control
- **THEN** the Editor omits the affected controls and keeps their actions in Tools and global search

#### Scenario: Invalid update
- **WHEN** a view registration contains an unknown zone or duplicate ID
- **THEN** the Editor disables the old revision and cancels its pending confirmation
