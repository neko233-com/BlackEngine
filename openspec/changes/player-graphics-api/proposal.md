## Why
Creators need to test a specific Windows player graphics API without changing their project or switching the editor renderer.

## What Changes
Add a session-only graphics selector to Build Settings for GPU gameplay projects. Bind the chosen API to player builds, embedded authentication and local Live sessions.

## Capabilities
### New Capabilities
- `player-graphics-api`: Choose and verify a Windows gameplay renderer.

## Impact
Requires the trusted engine's graphics-aware templates, Live and profile verification scripts. No project schema or editor GPU change.
