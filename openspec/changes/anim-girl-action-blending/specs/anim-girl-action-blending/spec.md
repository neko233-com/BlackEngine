## ADDED Requirements

### Requirement: Continuous actions
The player SHALL allow multiple gestures, interruptible transitions, walking and smooth framing changes.

#### Scenario: A new request during a gesture
- **WHEN** a new gesture interrupts a previous gesture
- **THEN** the next blend starts at the current pose and keeps support feet grounded

#### Scenario: Direct controls
- **WHEN** the player chooses an action from the HUD
- **THEN** it triggers the same behavior as its shortcut without also selecting the world

### Requirement: Shared native render features
The engine SHALL provide ordered batching, instance submission, water waves, skybox rendering and a native camera stack.

#### Scenario: Repeated characters
- **WHEN** multiple compatible instances share a mesh and material
- **THEN** a grouped GPU submission preserves their different animation times

#### Scenario: Transparent water and HUD
- **WHEN** a step disturbs the water
- **THEN** waves propagate on the fixed clock and the HUD is composed after world post processing

#### Scenario: Orbit
- **WHEN** the camera rotates without changing lighting
- **THEN** the sky direction changes without regenerating all sky faces
