## ADDED Requirements

### Requirement: Map both device types to actions
Players SHALL be able to change the physical keyboard and controller bindings for Attack and Parry independently. The eight-bit mapped mask SHALL retain its original meaning.

#### Scenario: Exchange two actions
- **WHEN** a valid profile exchanges attack and parry
- **THEN** the player SHALL trigger the same actions through the configured keys and buttons
- **AND** an invalid profile SHALL be diagnosed before accepting input

### Requirement: Preserve the order of host edges
Captured edges SHALL advance on input ticks and SHALL NOT be generated again by a held button or catch-up.

#### Scenario: Multiple samples before one step
- **WHEN** two device presses arrive in different samples before simulation
- **THEN** the earlier sample SHALL be consumed first and equivalent edges in the same sample SHALL be consumed once

#### Scenario: Disconnect or lose focus
- **WHEN** focus or the selected controller is lost
- **THEN** the session SHALL pause and rebase held actions on recovery
- **AND** combat requests already delivered SHALL remain intact
