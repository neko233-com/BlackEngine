## Why
Two separately hosted game sessions need reliable editor controls even while the inspector owns keyboard focus.

## What Changes
- Allow a docked Windows project player to pause, continue or single-step via fixed HWND messages.
- Relay transport hotkeys to the owning editor window without global hooks.

## Capabilities
### New Capabilities
- `player-transport`: native docked-player simulation control and keyboard routing.

## Impact
Only Windows player glue in tools/windows/emit-{audio,host,game-window}.ps1, dedicated tests and docs/player-transport.md. The independent Editor owns the toolbar and sending side. No changes to saved state or network protocols.
