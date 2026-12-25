## Why

BlackEngine needed built-in 2D/3D/VFX/audio authoring tools with editor-only
asset libraries, plus clean delegation for large 3D models to vbuilder or the
user's Blender MCP, and a searchable tag grouping covering historical plugins.
All GitHub access also needed automatic multi-channel mirror acceleration.

## What Changes

- Add VFX Studio (`src/editor/VfxNaming.wang`, `VfxTextures.wang`,
  `VfxStudio.wang`, `EditorVfx*` wiring, `src/tools/VfxStudioTool.wang`,
  `tools/vfx-studio.ps1`, `editor/vfx-assets/` with 96 editor-only procedural
  texture sheets and 12 presets) and strict
  `vfx_world_{module}_{unique}.prefab` / `vfx_ui_{module}_{unique}.prefab`
  naming plus project export with baked project-local textures.
- Add Pixel Studio (`src/editor/PixelStudio.wang`, `src/tools/PixelStudioTool.wang`,
  `tools/pixel-studio.ps1`, `editor/pixel-assets/`) and Audio Studio
  (`src/editor/AudioStudio.wang`, `src/tools/AudioStudioTool.wang`,
  `tools/audio-studio.ps1`, `editor/audio-assets/`), all editor-only assets.
- Add `BlackEngine-DCC-Blender`, `BlackEngine-MCP-Tripo`, `BlackEngine-MCP-Suno`
  adapter packages and `tools/dcc-blender.ps1`, `tools/mcp-adapters.ps1`;
  large 3D assets remain delegated to vbuilder or user-managed Blender MCP.
- Add `tools/github-mirror.ps1` multi-channel HTTPS mirror speed selection and
  wire optional GitHub cloning into `tools/ensure-vbuilder.ps1` while preserving
  canonical `origin` verification.
- Add CSV-first self-tagging per plugin (`tags.csv`) and aggregated searchable
  `tools/plugin-tags.csv` + `tools/plugin-tags.ps1`, covering all historical
  plugins and the new `AI` group.

## Capabilities

### New Capabilities

- `ai-authoring-tools`: built-in editor-only 2D/VFX/audio authoring modules,
  external 3D/DCC/MCP adapter boundary, GitHub mirror auto-acceleration, and
  CSV plugin tag grouping (`AI`).

## Impact

No runtime player module may reference `editor/vfx-assets`, `editor/pixel-assets`
or `editor/audio-assets`; exporting VFX prefabs bakes textures into project
`assets/`. External Blender/Tripo/Suno endpoints and hardware are optional and
explicitly unverified until configured and read back.
