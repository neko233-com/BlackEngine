## ADDED Requirements

### Requirement: Native and web pad controls

Gameplay hosts SHALL expose a standard controller to Wang through the existing 8-bit fixed-step mask without changing the ABI, using native OS APIs on devices and the Gamepad API in WebGPU builds.

#### Scenario: Controller joins a game
- **WHEN** a connected pad reports D-pad or left stick, or its face and shoulder buttons
- **THEN** left/right/up/down emit 1/2/4/8, west X or left shoulder emits 16, north Y or right shoulder emits 32, south A emits 64, and only the simultaneous menu and back/select chord emits 128 for reset
- **AND** each normalized stick direction engages at >= 0.35 and releases at <= 0.25, independent of D-pad state
- **AND** restart and the three 2D upgrade buttons are rising-edge actions while other controller buttons remain active while held

#### Scenario: Interleaved input
- **WHEN** different input sources hold controls during a frame without simulation steps
- **THEN** the held mask is their union and a sampled short press is retained for the next simulation tick, not every tick of a catch-up batch

#### Scenario: Loss of authority
- **WHEN** a device disconnects or a session loses input focus
- **THEN** stale gamepad directions and pending taps cannot move a character or request a restart
- **AND** unrelated local input is not discarded on gamepad disconnect
