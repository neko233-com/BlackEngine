## Why
CPU submission time is not GPU execution time. Event counts do not show pixels.
## What Changes
Measure GPU time and replay retained draw inputs on the original Windows player.
## Capabilities
### New Capabilities
- `gpu-frame-inspection`: GPU samples and selected frame replay.
## Impact
Windows single-player editor session, BEP1 optional fields, no release player dependency.
