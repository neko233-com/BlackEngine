## Why
Authors need independent keyboard, audio and presentation diagnostics for each docked player. Gameplay ticks and editor redraws cannot tell whether a player's native renderer presented a frame.

## What Changes
- Extend the Windows embedded project-player transport with idempotent keyboard and mute commands, state and recent/cumulative presentation counters.
- Retain shortcut forwarding, focus rules, linked transport and saved data. No system volume, global keyboard or Wang gameplay ABI changes.

## Capabilities
### New Capabilities
- `embedded-game-controls`: per-child switches and presentation statistics.

## Impact
Windows native player host emitters and Editor protocol consumers. Rebuild trusted preview binaries; older players reply zero.
