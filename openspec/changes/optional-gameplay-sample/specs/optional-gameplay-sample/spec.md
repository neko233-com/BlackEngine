## ADDED Requirements

### Requirement: Atomic one-time card reward

A host SHALL be able to grant both reward cards once using only the sample package and its tagged dependencies.

#### Scenario: Insufficient space
- **WHEN** only one slot in the stack remains and the player presses Collect
- **THEN** the deck remains unchanged and a fresh press can grant both cards after room is made

#### Scenario: Repeated collection
- **WHEN** the same encounter receives a second Collect after a successful claim
- **THEN** no additional reward is inserted

### Requirement: Independent visual timing

The sample SHALL expose screen coordinates without advancing gameplay.

#### Scenario: Camera and tween
- **WHEN** presentation samples the card after a claim
- **THEN** the path begins at its camera-projected position and reaches the deck icon after 240 ms without changing card count
