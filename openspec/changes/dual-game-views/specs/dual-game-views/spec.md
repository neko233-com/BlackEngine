## ADDED Requirements

### Requirement: Independent docked game sessions
The editor MUST retain a separate Scene view, require confirmation, and run two profile-aware native game windows without sharing writable player storage.

#### Scenario: Two players
- **WHEN** the user confirms F6 in a saved, valid gameplay project
- **THEN** build once and dock two distinct player processes for p1 and p2 with isolated persistence

#### Scenario: Restart one
- **WHEN** p1 is closed and restarted while p2 runs
- **THEN** retain p2's original process, reattach p1 to its own profile and close both on editor shutdown

#### Scenario: Invalid build
- **WHEN** the host does not advertise isolated profiles for the current executable and application
- **THEN** refuse to start either player
