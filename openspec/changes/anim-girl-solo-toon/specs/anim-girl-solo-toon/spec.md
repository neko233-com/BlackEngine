## ADDED Requirements

### Requirement: Solo viewer
The primary template SHALL draw a single actor. The batch stress test SHALL have a separate module-owned entry point.

#### Scenario: Inadvertent number key
- **WHEN** the user presses 5 or switches any normal camera control
- **THEN** no other actor can appear

#### Scenario: Stress scene
- **WHEN** the module test is launched explicitly
- **THEN** the crowd is visible independently of the main viewer

### Requirement: Sculpted cel shadows
The viewer SHALL retain the jaw silhouette and respond to lighting and pose changes.

#### Scenario: Fixed camera relighting
- **WHEN** the user changes the main light while the pose and camera stay fixed
- **THEN** the character exhibits changing lit and shaded areas with a distinct chin and neck separation

#### Scenario: Hair occlusion
- **WHEN** hair blocks the main light
- **THEN** cheek and eye fill limits fringe darkening independently of the deeper shadow on the neck
