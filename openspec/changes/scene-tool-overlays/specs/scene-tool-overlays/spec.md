## ADDED Requirements
### Requirement: Scene tool overlays
The native 3D Scene SHALL retain all navigation, transform, snap, visibility and projection commands without occupying a second horizontal toolbar row.
#### Scenario: Narrow workspace
- **WHEN** the Scene width is 552 physical pixels
- **THEN** transform icons form a left column, the top row and right orientation controls do not overlap, and projection appears beneath the compass
#### Scenario: Orbit
- **WHEN** the camera changes angle or elevation
- **THEN** the compass follows the world axes in the current camera basis without changing scene contents or picking matrices
