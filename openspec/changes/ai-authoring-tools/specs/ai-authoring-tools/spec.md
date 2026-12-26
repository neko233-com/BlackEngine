## ADDED Requirements

### Requirement: VFX prefab naming
VFX prefab filenames SHALL be `vfx_world_{module}_{unique}.prefab` for 3D world
effects and `vfx_ui_{module}_{unique}.prefab` for UI/Canvas effects, with
lowercase `[a-z][a-z0-9_]` module and lowercase alphanumeric unique token;
Decode and Save SHALL reject non-conforming names.

#### Scenario: Valid and invalid VFX prefab names
- **WHEN** a prefab is named `vfx_world_combat_hitspark.prefab` or `vfx_ui_hud_coinburst.prefab`
- **THEN** parsing yields the matching space, module and unique token
- **WHEN** a prefab uses uppercase, a trailing underscore, a missing token or an unknown prefix
- **THEN** parsing and saving reject it with an explicit error

### Requirement: Editor-only built-in assets
Built-in VFX texture sheets, pixel assets and audio samples SHALL live under
`editor/` and SHALL NOT be packaged into runtime player builds. VFX prefab
export to a project SHALL bake referenced built-in textures into
`assets/vfx/textures/` and reject any remaining editor-only reference.

#### Scenario: Export to a game project
- **WHEN** a VFX prefab referencing `vfx_tex_*` is exported into a project
- **THEN** referenced PNG sheets are baked under `assets/vfx/textures/` and the prefab's texture fields become project-relative paths
- **WHEN** an editor-only path remains in the exported prefab
- **THEN** the runtime boundary check returns false and export fails

### Requirement: Built-in 2D / VFX / audio authoring
The engine SHALL provide deterministic pure Wang authoring modules for VFX
prefabs, pixel painting, TexturePacker-grade sprite atlas / frame animation /
DC static atlas optimization, non-model 3D heightfield terrain and PCM audio
synthesis with headless VM and native verification.

#### Scenario: Headless authoring verification
- **WHEN** `tools/test-vfx-studio.ps1`, `tools/test-pixel-studio.ps1`, `tools/test-atlas-studio.ps1`, `tools/test-terrain-studio.ps1` and `tools/test-audio-studio.ps1` run
- **THEN** strict ownership checks, VM and native suites, CLI bake and preview/validation checks pass

#### Scenario: TexturePacker-grade atlas and frame animation
- **WHEN** a static DC atlas is optimized with maxrects/shelf packing, sorting, dedup, multipage, POT, rotation or extrude
- **THEN** the packed sheet and `blackengine.atlas/1` / TexturePacker-compatible Hash or Array metadata validate without overlap or out-of-bounds rects
- **WHEN** frame animations are composed and then sliced back
- **THEN** extracted frame RGBA matches the source pixels (including trim and rotation inverse)

### Requirement: External 3D and AI MCP boundary
Large 3D modeling SHALL delegate to vbuilder or user-managed Blender MCP.
Blender, Tripo and Suno adapters SHALL validate envelopes and asset paths,
require explicit local endpoints or install guards, and store no credentials in
the repository. User-owned local copies SHALL be authoritative and SHALL NOT be
overwritten or checked against upstream git origin. Live third-party service
verification is out of engine scope.

#### Scenario: User-owned local copy
- **WHEN** `-LocalCopy` or `BE_AI_LOCAL_COPY` points to a user-modified directory
- **THEN** install/report paths skip GitHub mirror download and upstream git origin checks, mark `upstreamTracked:false, userEditable:true`, and leave local edits untouched

#### Scenario: Offline adapter status
- **WHEN** no local Blender/MCP endpoint is configured
- **THEN** adapters report an explicit `[blocked]` status, reject unsafe import paths, and never claim generated 3D or audio success

### Requirement: GitHub mirror auto acceleration
All GitHub access in authoring install flows SHALL select from multiple HTTPS
mirror channels by measured speed, fail over across all channels, and keep
canonical repository `origin` verification.

#### Scenario: Mirror selection and canonical origin
- **WHEN** a GitHub clone or download is requested
- **THEN** at least three HTTPS channels are probed, ranked by measured latency, and tried in order on failure
- **WHEN** `ensure-vbuilder.ps1` clones through a mirror
- **THEN** `git origin` is restored to the canonical GitHub URL so strict origin checks pass

### Requirement: Editor GUI docking
The built-in authoring tools SHALL be exposed as dockable Editor GUI windows
with `Window/` menu entries, keyboard shortcuts, deterministic control layout
and hit-testable actions driven through `Studio` dispatch and `WindowInput`.

#### Scenario: Dock, dispatch and act
- **WHEN** `f4`–`f8` or `Window/<Tool> Studio` is invoked in the Editor
- **THEN** the corresponding dock tab activates and its controls execute deterministic authoring actions (VFX preset/layer/count, Atlas optimize, Terrain generate, Pixel paint, Audio synth) with status feedback

### Requirement: CSV plugin tags
Every plugin SHALL own a `tags.csv`, and the aggregated CSV SHALL support
search and grouping, including an `AI` group for all new authoring tools and
tags for all historical plugins.

#### Scenario: Search and group plugins
- **WHEN** `tools/plugin-tags.ps1 -Action group -Group AI` or `-Action search -Query vfx` is run
- **THEN** matching AI authoring tools and tagged historical plugins are returned from the CSV index
- **WHEN** `tools/plugin-tags.ps1 -Action check` is run
- **THEN** every plugin's self `tags.csv` matches the aggregated master CSV with unique IDs
