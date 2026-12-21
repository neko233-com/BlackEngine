## ADDED Requirements

### Requirement: Guard desktop Steam lifecycle
The standalone SDK SHALL initialize Steamworks via explicit desktop bindings, verify the expected App ID before enabling calls and stop a successfully initialized session exactly once.

#### Scenario: Ready client
- **WHEN** the Steamworks initializer succeeds and ISteamUtils reports the expected App ID
- **THEN** the host can poll overlay capability and pump callbacks until shutdown

#### Scenario: Failed initialization
- **WHEN** the initializer fails
- **THEN** the client exposes the failure and skips utils, callbacks and shutdown

#### Scenario: Wrong game or missing interface
- **WHEN** initialization succeeds but the App ID differs or the utils pointer is null
- **THEN** the SDK immediately shuts down and rejects all further session calls until a successful retry

### Requirement: Explicit integration boundary
The package SHALL keep Valve redistributables external and avoid fallback to offline simulation.

#### Scenario: Missing local library
- **WHEN** a game requests a live client and the matching library cannot load
- **THEN** the loader reports failure instead of claiming successful initialization
