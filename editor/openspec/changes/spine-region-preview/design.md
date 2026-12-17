## Context
Project single-click selects only and double-click activates the IDE. Use a separate inspection action, not a file association.

## Goals / Non-Goals
Sample actual region geometry and matrices in both spaces. No commercial SDK, binary .skel, game host or arbitrary executable loading.

## Decisions
- The engine package owns bounded JSON and atlas parsing, slot order, transforms and colors. wang-gui owns native texture batches. Editor owns project validation, framing, perspective projection, controls and texture lifetime.
- rig_panel.wang and tests/rig_panel.test.wang belong to the UI lane. Workspace integration, preview renderer, package inclusion and integration tests belong to the main lane.
- World projects the rig on an upright plane in a 3D camera with perspective-correct UVs. Canvas uses orthographic pixels. No atlas is a supported bones-only state; malformed attachments must not silently display unrelated textures.
- Reuse a loaded texture until explicit reload/close. Bound file sizes and resolve only plain project-local files. No writes to inspected sources.

## Risks / Trade-offs
Unsupported features must report an error; this is not general Spine compatibility. Use a generated original fixture, real GPU captures and bad input tests, not only parser success.
