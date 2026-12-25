# Terrain Studio built-in editor assets

Editor-only built-in sample heightmaps, splat maps, shaded relief previews and `blackengine.terrain/1` documents for the 3D non-model heightfield authoring tool (`src/editor/TerrainStudio.wang`).

**Packaging boundary:** `editor/terrain-assets/` is owned by the editor, never copied into a project's `assets/` folder, and never packaged into runtime player builds. Both `tools/terrain-studio.ps1` and `src/tools/TerrainStudioTool.wang` reject any output path containing an `assets` segment or `..`. These are heightfield authoring samples, not GLB/FBX models.

## Contents

- `catalog.json` — `terrain-studio-assets/1` manifest with `editor_only: true`, preset metadata (profile, seed, tile size, erosion iterations, tags, frame hash) and SHA-256 + byte size for all 32 files.
- `<name>/terrain.json` — deterministic `blackengine.terrain/1` document (Q16 height array + RGBA splat weights + metadata + hash) for each of the 8 presets.
- `<name>/height.png` — 8-bit grayscale RGBA height preview (`R=G=B=height>>8`, `A=255`), 48x48.
- `<name>/splat.png` — RGBA splat weights, 48x48.
- `<name>.preview.png` — shaded relief + splat tint 64x64 RGB preview.

Presets: `meadow`, `volcano`, `valley`, `mesa`, `archipelago`, `snowpeak`, `desert`, `cavern`. All heightfields are generated arithmetically from integer value-noise/fbm in `src/editor/TerrainStudio.wang`; no third-party heightmap or model data is copied.

## Rebuild and verify

```powershell
pwsh -NoProfile -File ./tools/terrain-studio.ps1 bake
pwsh -NoProfile -File ./tools/terrain-studio.ps1 validate
pwsh -NoProfile -File ./tools/test-terrain-studio.ps1
```
