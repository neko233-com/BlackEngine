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

### Requirement: Responsive variable resolution
The stylesheet SHALL resolve typed aliases and nested fallbacks for each applicable viewport interval.

#### Scenario: An alias changes on a wider display
- **WHEN** a later root declaration overrides a radius at the media threshold
- **THEN** references to that radius resolve to the override only within its interval
- **AND** invalid reference cycles reject the candidate before it replaces the active theme
