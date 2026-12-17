## ADDED Requirements

### Requirement: Non-intrusive track meters
The mixer SHALL measure the peak absolute sample of each channel after routing, gain and ducking, without changing the mixed PCM.

#### Scenario: Simultaneous sources cancel
- **WHEN** a bus source and a monitored input on the same track cancel at a sample
- **THEN** the meter uses their signed sum before measuring amplitude

#### Scenario: Overload
- **WHEN** talkers together exceed PCM16 range
- **THEN** voice preserves the pre-limit peak and master matches the limited stereo output

### Requirement: Private diagnostics
The host SHALL expose aggregate snapshots without samples, participant identities, device names or authorization tokens.

#### Scenario: Revoked participant
- **WHEN** a remote authorization is revoked before the next playout block
- **THEN** statistics from the stale queue are excluded immediately

### Requirement: Inspectable offline mix
The engine SHALL provide an offline monitor with the same values in command output and the editor.

#### Scenario: Local capture is isolated
- **WHEN** two local capture sources are mixed with stereo music without monitoring
- **THEN** the output matches the music samples exactly and reports two sending participants

#### Scenario: Navigate the timeline
- **WHEN** the user selects a 20 ms block in a saved sequence
- **THEN** F8 shows that block's channel peaks and the debug snapshot reports the corresponding time and block

#### Scenario: Invalid replacement
- **WHEN** an invalid or incomplete sequence is opened or refreshed
- **THEN** partial or stale data cannot be copied as the current report
