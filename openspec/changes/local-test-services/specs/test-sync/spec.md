## ADDED Requirements

### Requirement: Opt-in loopback session
Server SHALL listen only at 127.0.0.1, support named two-player rooms in frame or state mode, bound input size and reject stale or invalid messages before mutation.

#### Scenario: Server-authoritative snapshot
- **WHEN** p1 sends the next numeric snapshot in a ready state room
- **THEN** both players receive identical ordered state and p2 cannot override it

#### Scenario: Disconnect
- **WHEN** either participant leaves
- **THEN** the other receives a reset and previously queued inputs are discarded
