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

### Requirement: Separate source validation from release validation

The sample SHALL allow an offline comparison of explicitly staged local libraries without editing the original manifests, lock or package cache.

#### Scenario: Check an unpublished fix
- **WHEN** all four libraries and wang-json are staged in a guard-owned directory
- **THEN** the checker SHALL validate each source entry independently as well as the combination
- **AND** the same configured short press, failed grant, retry and completion SHALL be exercised on the original lock and the candidate
- **AND** success with local source SHALL NOT satisfy the tagged release check
