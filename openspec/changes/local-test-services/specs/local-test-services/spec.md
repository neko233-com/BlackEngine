## ADDED Requirements

### Requirement: Signed update test origin
Developers SHALL explicitly start and stop a loopback-only feed and retain update authentication regardless of transport.

#### Scenario: Serve a feed
- **WHEN** a developer requests a known signed update object
- **THEN** serve only safe regular files, never private keys or arbitrary paths

#### Scenario: HTTP
- **WHEN** an updater is explicitly configured with HTTP
- **THEN** warn once, reject redirects and validate signed data as for HTTPS

### Requirement: Optional multiplayer relay
The local service MUST isolate rooms, seats and ordered ticks without starting on project open.

#### Scenario: Frame pair
- **WHEN** both players submit inputs for the next tick
- **THEN** deliver the same ordered frame to each participant
