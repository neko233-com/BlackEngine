## ADDED Requirements
### Requirement: Scene rail and increment fields
The editor SHALL keep a single Scene toolbar above the viewport, a separate left transform rail and accessible orientation controls in split and classic layouts.
#### Scenario: Inspect transforms at normal width
- **WHEN** a user opens a 3D Scene in the default split layout at 1920×1080
- **THEN** the current transform is highlighted on the left and move, rotate and scale snap values are visible in the top toolbar with separate icons
#### Scenario: Compact column
- **WHEN** the Scene column is resized to 552 pixels
- **THEN** all twenty commands retain distinct targets and numeric values take precedence over increment icons
#### Scenario: Inspect hidden objects
- **WHEN** the width allows a count
- **THEN** the visibility control displays the hidden object count including zero and reflects temporary show-all state
### Requirement: Increment wheel input
The Scene toolbar SHALL cycle the hovered move, rotate or scale value using the same ordered preset list as the corresponding menu.
#### Scenario: Wheel over a numeric field
- **WHEN** the user scrolls over an increment control with no editor or modal active
- **THEN** only that value changes by the signed step count, clamping at both ends without changing snap mode, camera or project
#### Scenario: Wheel outside an increment
- **WHEN** the event targets a different control or has zero delta
- **THEN** the increment handler does not consume it or mutate settings
