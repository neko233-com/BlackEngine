## 1. VFX Studio + editor-only texture library

- [x] 1.1 Strict `vfx_world_{module}_{unique}.prefab` / `vfx_ui_{module}_{unique}.prefab` naming and path rules
- [x] 1.2 96 deterministic built-in procedural texture sheets + 12 presets under `editor/vfx-assets`
- [x] 1.3 Editor `VfxStudioPanel` + `EditorVfx*` wiring, deterministic preview, undo, save/load, export boundary
- [x] 1.4 Wang CLI + `tools/vfx-studio.ps1` + `tools/test-vfx-studio.ps1` headless gate

## 2. Pixel and Audio authoring tools

- [x] 2.1 Pixel Studio (`src/editor/PixelStudio.wang`, CLI, `editor/pixel-assets`, headless gate)
- [x] 2.2 Audio Studio (`src/editor/AudioStudio.wang`, CLI, `editor/audio-assets`, headless gate)

## 3. DCC / MCP adapters and GitHub mirror acceleration

- [x] 3.1 `BlackEngine-DCC-Blender`, `BlackEngine-MCP-Tripo`, `BlackEngine-MCP-Suno` packages and pwsh adapters
- [x] 3.2 `tools/github-mirror.ps1` multi-channel speed selection + `ensure-vbuilder.ps1` wiring
- [x] 3.3 Offline deterministic tests for mirror, adapters and optional install guards

## 4. CSV plugin tag grouping (AI + historical)

- [x] 4.1 Per-plugin self `tags.csv` and aggregated `tools/plugin-tags.csv`
- [x] 4.2 `tools/plugin-tags.ps1` list/search/group/check/sync/add and offline tests

## 4b. TexturePacker-grade Atlas Studio and non-model 3D Terrain Studio

- [x] 4b.1 `AtlasStudio.wang`: shelf/maxrects-bssf, sort, dedup aliases, multipage, POT/square, rotation, extrude, trim, animation compose/slice, TexturePacker Hash/Array metadata, DC static atlas optimization
- [x] 4b.2 `AtlasStudioTool.wang`, `tools/atlas-studio.ps1`, `editor/atlas-assets/`, 21 VM + 21 native tests
- [x] 4b.3 `TerrainStudio.wang`: Q16 heightfield + RGBA splat, 7 profiles, 5 sculpt modes, erosion, 8 editor-only presets, 10 VM + 10 native tests

## 5. Local user-owned third-party copies

- [x] 5.1 `-LocalCopy` / `BE_AI_LOCAL_COPY` on `dcc-blender.ps1` and `mcp-adapters.ps1`: user edits stay authoritative, no upstream git fetch/pull/origin check, no mirror download
- [x] 5.2 Third-party live handshake / model / audio / hardware verification explicitly out of engine scope (users maintain their own local copies)

## 6. Editor GUI docking

- [x] 6.1 `src/editor/AuthoringWindow.wang` + `Studio.wang`: 5 dockable windows (VFX/Atlas/Terrain/Pixel/Audio Studio), `Window/` menu, `f4`–`f8` shortcuts, deterministic panel actions and status labels
- [x] 6.2 `tests/EditorAuthoringDock.test.wang` + `tools/test-authoring-dock.ps1`: 19 VM + 19 native headless checks

## 7. Out of scope / follow-up

- [ ] 7.1 Live network mirror speed ranking on Windows / macOS / Linux
- [ ] 7.2 Windows GDI surface / full-window visual screenshot verification of the docked panels (GDI surface host-only; macOS headless verified layout and hit map without GDI)
