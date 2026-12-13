## ADDED Requirements

### Requirement: Opt-in loopback session
A Windows project player SHALL connect only for explicit sync arguments on a profile launch, using loopback without proxy or redirection. It MUST NOT read or write saved gameplay or apply profile updates during that session.

#### Scenario: Invalid selection
- **WHEN** a user supplies a malformed room, port or mode or requests a 2D state mirror
- **THEN** the player rejects the arguments before opening a connection

#### Scenario: Ordinary Duo
- **WHEN** no sync mode is supplied
- **THEN** startup, input and save handling remain independent and require no service

### Requirement: Ordered gameplay and snapshot tests
Both seats SHALL process strictly ordered packets, reject malformed data and stop on transport failure or peer reset.

#### Scenario: Paired inputs
- **WHEN** both seats submit inputs for a frame
- **THEN** each advances one Wang gameplay tick with identical ordered seats, using the union of the masks unless a project callback is supplied

#### Scenario: Project-owned input routing
- **WHEN** a Windows gameplay project supplies src/duo.wang
- **THEN** frame mode passes the session, ordered tick, P1 mask and P2 mask separately into its Wang callback and validates all 68 output floats before rendering
- **AND** invalid callback output fails the session rather than reverting to a shared avatar

#### Scenario: State observer
- **WHEN** P1 sends a valid 3D pose
- **THEN** P2 renders that pose without controlling P1, and receiving snapshots counts as observer activity

#### Scenario: Peer loss
- **WHEN** a peer or relay disappears
- **THEN** end the affected session with an observable failure and no offline save mutation
