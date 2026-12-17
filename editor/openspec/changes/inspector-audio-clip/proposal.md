## Why

Creators need to identify a sound, see both channels and isolate a region without running a game or editing source assets. Full-file scans during every pointer event are too expensive at the supported input limit.

## What Changes

- Route validated WAV selection from Project to the shared 2D and 3D Inspector.
- Incrementally index PCM16 extrema, render an exact selected range and publish frame coordinates in workspace diagnostics.
- Bind Windows output to explicit playback input. Keep device cleanup independent of scene and asset lifetimes.

## Capabilities

### New Capabilities

- `inspector-audio-clip` provides bounded, read-only waveform inspection and playback controls.

## Impact

Project browsing, workspace input, Inspector UI, the Windows output adapter and headless fixtures. No change to source files or player formats.
