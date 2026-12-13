## Why

Static scenes and independent spin flags cannot describe gameplay that survives a live change. Put authored input, timed transitions and actions in bounded scene data, not downloaded programs.

## What Changes

Add deterministic, reloadable scene state tables to the native players and WebGPU. Keep BE2/BE4 validation and render each scene in one draw.

## Capabilities

### New Capabilities

- `player-behavior`: locally compiled behavior runtime and state migration across verified scene replacements.

## Impact

Scene tools, Wang API, shaders and native/WebGPU hosts. No dynamic code, changes to signers or extra dependencies.
