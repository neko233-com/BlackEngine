## Why
Wang game code cannot distinguish a gamepad from keyboard or touch after the host merges masks. Authors need a controller-only layout without editing the engine or hardcoding the layout in a framework.

## What Changes
Add an optional root gamepad.settings.json compiled for native Windows, Android, iOS and WebGPU gameplay players. Preserve the standard mapping when absent.

## Capabilities
### New Capabilities
- project-gamepad-bindings: strict controller maps applied before the existing 8-bit gameplay entry.

## Impact
Only gameplay builds. No Steam SDK, new Wang ABI, simulation speed change, cloud preferences or runtime rebinding.
