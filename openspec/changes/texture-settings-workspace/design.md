## Context
The editor runs on Windows x64, uses wang-gui and has separate browser, sprite importer and game documents. No project code runs on open.

## Goals / Non-Goals
Show the real selected image without replacing Scene/Game, and make configuration discoverable. No project schema changes, Unity import compatibility, platform emulation or arbitrary SVG execution.

## Decisions
- Browser owns visible-row textures, invalidation and path validation. A separate editor decoder owns bounded Windows rasterization; each client releases its own GL textures.
- The Inspector owns one selected preview, changes channel on request, supports a transparent checkerboard and larger preview. Only activated assets PNGs can enter the existing sprite sidecar flow.
- Use modal, client-area settings windows with exclusive input. Keep game form drafts, revision checks, device picker, undo and task launch at the workspace boundary.
- File ownership: decoder, browser and settings modules with their own probes; workspace integrates menus, Inspector, tests and documentation.

## Risks / Trade-offs
Decode is synchronous with bounded input and reduced output. Unsupported content fails closed. The modal panels are not detached OS windows. Embedded game child windows cannot be covered by parent GL content.
