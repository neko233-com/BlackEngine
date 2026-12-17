## ADDED Requirements

### Requirement: Independent embedded input and audio
A Windows project player SHALL apply explicit keyboard and mute commands only to its own embedded instance and expose the acknowledged state without changing playback or any other instance.

#### Scenario: Held key when keyboard is disabled
- **WHEN** the editor disables gameplay keys while a movement key is down
- **THEN** the next unsubmitted input omits held and queued keyboard actions, retains pointer and gamepad actions and still forwards editor playback shortcuts

#### Scenario: Restore keyboard
- **WHEN** keyboard input is enabled again
- **THEN** require fresh gameplay key presses and never replay a previously held key

#### Scenario: Active voices
- **WHEN** the editor mutes one seat during playback
- **THEN** silence that player's current and future output, preserve mute through device recreation, and restore normal gain on unmute without restarting gameplay or changing system volume

#### Scenario: Invalid target
- **WHEN** an unsupported, detached or non-profile player receives a control message, or lParam is nonzero
- **THEN** do not apply the command or report a positive acknowledgement

### Requirement: Measured per-seat presentations
The embedded host SHALL report the number of successful presentations during the last second and the cumulative total independently of gameplay and editor redraws.

#### Scenario: A hidden or paused player
- **WHEN** no successful presents have occurred for a second
- **THEN** the recent count is zero and the lifetime count does not advance

#### Scenario: Rendering with the simulation paused
- **WHEN** a paused player continues to present frames
- **THEN** each successful WGL swap or D3D12 present increments its own count without advancing the held simulation tick

#### Scenario: Occlusion and device recovery
- **WHEN** D3D12 skips, returns occlusion status, or retries a removed device
- **THEN** count only the completed successful submission, not skipped or failed attempts
