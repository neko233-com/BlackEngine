## ADDED Requirements

### Requirement: Explicit local sync
The editor SHALL offer frame synchronization for 2D and 3D gameplay and state synchronization for 3D gameplay only, while keeping independent Duo as the default.

#### Scenario: Mode selected
- **WHEN** the user selects a network mode
- **THEN** do not launch a service, run a project or change a document

#### Scenario: Service unavailable
- **WHEN** network Duo is requested before a manually launched sync server is ready
- **THEN** explain how to start the service without building or falling back to independent mode

### Requirement: One linked session
The editor MUST bind two explicitly confirmed players to one fresh local room, with no persistent gameplay state, local pause or single-client restart.

#### Scenario: Linked play
- **WHEN** a confirmed network session starts with a verified player
- **THEN** launch two native clients with the same mode and room, synchronizing the two input masks in frame mode or mirroring P1 on P2 in state mode

#### Scenario: Project-specific frame semantics
- **WHEN** a Windows gameplay project supplies `src/duo.wang`
- **THEN** describe synchronized inputs without assuming that both seats control one actor; the project may interpret P1 and P2 separately and projects without the entry still use bitwise OR
- **AND** distinguish memory-only linked sessions from independent saves bound to the staged source digest

#### Scenario: Disconnection
- **WHEN** either player or the local service exits
- **THEN** stop both players and require another confirmation with a new room to restart

#### Scenario: Independent run
- **WHEN** the user selects independent Duo or starts solo playback
- **THEN** send no network arguments and preserve the original save and control behavior
