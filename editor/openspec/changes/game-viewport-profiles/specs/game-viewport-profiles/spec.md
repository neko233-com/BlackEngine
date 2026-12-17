## ADDED Requirements
### Requirement: Independent native game frames
The Editor SHALL let authors fit each docked player to an independently chosen aspect, rotate a constrained view and arrange a pair horizontally or vertically.
#### Scenario: Different devices
- **WHEN** a developer chooses a landscape aspect for P1 and a portrait aspect for P2
- **THEN** both native clients use centered maximum inner rectangles at the selected ratios, without relaunching either process, changing accounts or modifying project files
#### Scenario: Resize and restore
- **WHEN** a user rotates one profile, changes workspace dimensions or stacks a pair
- **THEN** resolve geometry from the new available panes, not the previous fitted output, and return to full original rectangles on restoring Free and the original layout
#### Scenario: Linked debugging
- **WHEN** the aspect of a held linked pair changes
- **THEN** retain the held tick and player identities and allow stepping and resuming through the normal linked controls
### Requirement: Searchable preview-only settings
The Game tab SHALL offer Free, standard aspects, project and device dimensions, and bounded custom input without editing the project's game settings.
#### Scenario: Search and cancel
- **WHEN** the device picker is open
- **THEN** draw only visible rows above hidden child windows; Esc cancels without changing either profile
#### Scenario: Custom dimensions
- **WHEN** the user enters a valid custom width and height
- **THEN** offer them as a preview choice and reject invalid or unbounded entries without resizing the player
