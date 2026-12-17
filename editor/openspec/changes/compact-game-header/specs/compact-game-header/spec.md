## ADDED Requirements
### Requirement: Responsive Game controls
The Editor SHALL separate single-view project actions from aspect, scale and play focus and preserve existing viewport geometry.
#### Scenario: Static 3D preview
- **WHEN** the user resizes the Game column from 552 to 1668 pixels
- **THEN** the second row fits the current aspect, scale, play focus and four camera controls without overlap
#### Scenario: Native play
- **WHEN** a native player attaches
- **THEN** show the actual player controls instead of camera editing and keep the dual player controls independent
