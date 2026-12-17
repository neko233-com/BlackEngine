## ADDED Requirements

### Requirement: Mini-game Wang session
The mini-game host SHALL consume the local compiled Demo2D sprite module directly, without a browser or replacement simulation, using a 60 Hz accumulator and at most eight ticks per display frame.

#### Scenario: Single-tick gesture
- **WHEN** a reset or upgrade press is released before a slow frame
- **THEN** the press is consumed on exactly the first tick and the remaining ticks receive only held directions

#### Scenario: Background and resume
- **WHEN** the host is hidden and shown
- **THEN** input and timing are cleared, sounds stop, the session survives and the first resumed frame does not advance simulation

### Requirement: Mini-game graphics and input
The adapter SHALL draw Wang sprites in order using the first platform canvas, local atlas and WebGPU, and map touch input to the same fitted game rectangle.

#### Scenario: Aspect and orientation
- **WHEN** the device changes size or has a different aspect ratio
- **THEN** preserve the game aspect and ignore touch starts in the letterbox area

#### Scenario: Invalid session
- **WHEN** an essential runtime resource or sprite ABI call fails
- **THEN** report the failure and stop the frame loop without switching to a web or mock game

#### Scenario: Close
- **WHEN** the caller closes the game more than once
- **THEN** cancel animation, unregister events and destroy the session, buffers and audio only once
