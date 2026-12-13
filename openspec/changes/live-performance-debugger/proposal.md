## Why
The Game Stats footer reports FPS and frame count, not where a frame spent time or what the native player actually submitted.
## What Changes
- Expose real single-player Play captures in the Performance dock, including timeline, frame selection, phase breakdown, process memory and draw events.
## Capabilities
### New Capabilities
- `live-performance-debugger`: view native frame measurements and submissions without pausing gameplay.
### Modified Capabilities
None.
## Impact
Editor workspace, window menu, player lifecycle; requires matching BlackEngine windows-performance-stream for data.
