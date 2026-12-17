## Why
Large levels and cutscenes need bounded downloads. A missing graphics API must not strand users on a blank player screen.

## What Changes
- Add authenticated asset ranges and explicit Wang publisher handoff.
- Cook mipmapped KTX textures and select atlas-local sprite levels.
- Expose the Web graphics order, optional offline iOS fallback and editor control replay.

## Capabilities
### New Capabilities
- `streaming-assets-and-player-targets` covers streaming, texture cooking and player selection.

## Impact
Local CLI, Web and platform shells, editor workspace, tests and documentation. Existing signed BE4 feeds retain their separate trust model.
