## ADDED Requirements
### Requirement: Windows project post processing
The Editor SHALL support an optional explicit post volume for Windows 2D and 3D gameplay and reject invalid configurations.
#### Scenario: Enabled
- **WHEN** a valid volume is enabled and the user rebuilds
- **THEN** both Windows players apply the volume to the composed picture before presenting
#### Scenario: No post
- **WHEN** the volume is absent or disabled
- **THEN** no post draw is added and the original output is preserved
#### Scenario: Invalid volume
- **WHEN** the asset violates the field contract
- **THEN** report the problem without silently replacing the user's settings
#### Scenario: Numeric adjustments
- **WHEN** the operator drags a value slider
- **THEN** the value follows the pointer within limits, release creates a single undo step, and cancellation restores the original value
#### Scenario: Concurrent settings edit
- **WHEN** the file on disk changes since it was loaded
- **THEN** saving refuses to replace it and retains the pending edits
