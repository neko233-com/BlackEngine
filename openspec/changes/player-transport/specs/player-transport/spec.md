## ADDED Requirements

### Requirement: Embedded transport
A docked Windows project player MUST support editor control without changing standalone behavior.

#### Scenario: Step while paused
- **WHEN** an editor sends multiple step commands
- **THEN** each command advances exactly one simulation tick and leaves the player paused
- **AND** play resumes without accumulated paused time

#### Scenario: Shortcuts in the game
- **WHEN** the focused child receives Ctrl+P, Ctrl+Shift+P or Ctrl+Alt+P
- **THEN** route stop, toggle or step to its parent without repeat storms

#### Scenario: Standalone
- **WHEN** the player is not a profiled editor child
- **THEN** a transport query does not acknowledge support and transport messages do not take effect
