## ADDED Requirements
### Requirement: Windows project post processing
The player build SHALL support an optional explicit post volume for Windows 2D and 3D gameplay and reject invalid configurations.
#### Scenario: Enabled
- **WHEN** a valid volume is enabled and the user rebuilds
- **THEN** both Windows players apply the volume to the composed picture before presenting
#### Scenario: No post
- **WHEN** the volume is absent or disabled
- **THEN** no post draw is added and the original output is preserved
#### Scenario: Invalid volume
- **WHEN** the asset violates the field contract
- **THEN** report the problem without silently replacing the user's settings
