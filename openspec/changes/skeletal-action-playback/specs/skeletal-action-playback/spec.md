## ADDED Requirements

### Requirement: Drive joint poses from accepted world steps
The player SHALL drive a procedural joint chain from accepted actions and isolate animation time from gameplay events.

#### Scenario: Interrupt an attack
- **WHEN** an attack hits during movement and a dodge is buffered in hit stop
- **THEN** the palette and event age SHALL remain fixed until the next advancing world step
- **AND** the dodge SHALL blend from the displayed pose, including when the previous transition is incomplete
- **AND** sampling the presentation SHALL NOT change damage, input or replay outcomes

#### Scenario: Reject a mismatched skeleton
- **WHEN** the target has an incompatible joint hierarchy
- **THEN** the rig SHALL reject the blend without publishing a partial pose
