## Why

A local editor visibility mask must not determine packaged content. Authors need a persistent, inheritable switch to suppress parts of the scene while keeping them editable and ready to reactivate.

## What Changes

- Add an optional boolean active flag to be.scene/1 nodes. Derive effective state in the checked traversal.
- Filter geometry, binding queries and player material requirements by effective state, not just the local flag.
- Keep inactive source references checked and dependency-tracked, and reject builds with no renderable nodes.
- Prove the packaged result in a disposable hardware WebGPU browser using independently flattened controls.

## Capabilities

### New Capabilities
- `scene-active-state`: authoring-time subtree activation for 3D scenes.

## Impact

Engine owns tools/read-scene.ps1, cook-scene.ps1, player.ps1, model-import.mjs and its test, test-scene-active.ps1, web/verify-scene-active.mjs, AGENTS.md, docs/players.md, docs/webgpu-web-validation.md and docs/interface-lock.md. Editor owns its own repository and integration. No new BE2 runtime fields or player ABI changes.
