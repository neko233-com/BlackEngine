## ADDED Requirements

### Requirement: Initial editable view
The desktop Editor SHALL open each 3D Scene with Natural perspective active for rendering, picking and navigation, independently of Game.

#### Scenario: New workspace
- **WHEN** a 3D project opens or reopens
- **THEN** the first Scene frame uses a positive perspective focal length and shows Persp without a lens command
- **AND** the existing Game camera, scene contents and undo history are unchanged

#### Scenario: Manual selection
- **WHEN** the user toggles to Ortho, resets the pose or focuses another panel
- **THEN** the manual projection is retained until the user switches back or starts another workspace

#### Scenario: Sprite project
- **WHEN** a Demo2D gameplay project opens
- **THEN** its Scene retains the atlas view without a 3D projection control
