## ADDED Requirements

### Requirement: Authored framing
A stopped Demo3D Game view SHALL use the scene camera by default and expose an explicit switch to the legacy slot diagram.

#### Scenario: Frame and resize
- **WHEN** the user changes aspect, orientation, scale or viewport size
- **THEN** the Game view uses the current client rectangle, player projection and scene camera, without changing Scene navigation or the game documents

#### Scenario: Inspect bounds
- **WHEN** the user displays the camera guides
- **THEN** Scene displays the corresponding clipped world-space framing without changing the Game image or picking

### Requirement: Author a shot
The Editor SHALL support changing camera position, target and vertical field of view in the scene document.

#### Scenario: Edit and reopen
- **WHEN** the user applies a valid camera field and then undoes, redoes, saves or reopens
- **THEN** the Game view follows that scene revision and unrelated source remains intact

#### Scenario: Align to Scene
- **WHEN** the user explicitly aligns to a perspective Scene view
- **THEN** its position, direction and vertical field of view become one undoable camera edit, preserving the focus distance

#### Scenario: Bad value
- **WHEN** the user supplies an invalid lens or degenerate pose
- **THEN** the edit is refused with a diagnostic and the prior camera and revision are retained
