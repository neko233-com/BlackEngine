## Why
The mapped eight-bit mask has no parry bit. Merging pending keyboard and pad flags also loses the order of unsimulated samples.

## What Changes
Bind physical buttons and keys to shared action names. Preserve the existing mask adapter, read an optional profile, and order host edges independently of combat time.

## Capabilities
### New Capabilities
- `chrono-action-mapping` covers configurable device actions and ordered handoff to a fixed simulation.

## Impact
ChronoArena input, host, HUD, staging and focused tests. No change to the be.gamepad/1 wire format.
