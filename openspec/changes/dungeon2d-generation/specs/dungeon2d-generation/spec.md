## ADDED Requirements

### Requirement: Generate seeded playable rooms

The optional package SHALL produce reproducible room rectangles, parent and depth metadata, corridors and an objective sequence for a bounded configuration.

#### Scenario: Replay a seed

- **WHEN** the same valid seed and generation settings are used twice
- **THEN** both grids and room hierarchies agree and the door separates the exit from the start

#### Scenario: Reject a budget overflow

- **WHEN** dimensions, room sizes or seed exceed the declared limits
- **THEN** generation reports an error before allocating a playable map

### Requirement: Validate authored progression

The package SHALL accept a finite integer tile layer and validate its cardinal connectivity with the door locked and unlocked.

#### Scenario: Key behind door

- **WHEN** reaching the key requires crossing the locked door
- **THEN** the layer is rejected and no player can spawn

#### Scenario: Door bypass

- **WHEN** a side corridor allows reaching the exit before acquiring the key
- **THEN** the layer is rejected even when every tile and marker is otherwise valid

### Requirement: Share cardinal movement rules

The package SHALL provide paths and a player that obey the same walls, boundaries and door state.

#### Scenario: Complete a floor

- **WHEN** the player follows a route to the key and then to the exit
- **THEN** crossing the unlocked door succeeds and the run ends at the exit

#### Scenario: Invalid step

- **WHEN** the player tries to cross a locked door, enter a wall, move diagonally or take a second step after escape
- **THEN** position, inventory and successful step count stay unchanged

### Requirement: Play a native expedition

The optional demo SHALL route keyboard events and its verification replay through the same movement function. It SHALL allow the player to restart a floor, enter the next only on reaching the exit and restore a validated in-session checkpoint without altering the base library.

#### Scenario: Cross a floor

- **WHEN** a player reaches an unlocked exit and confirms
- **THEN** the next seeded floor starts with no key, and completing the third floor allows a fresh run

#### Scenario: Corrupt checkpoint

- **WHEN** the player attempts to restore a damaged or impossible movement tape
- **THEN** both the active player and the last valid checkpoint survive unchanged
