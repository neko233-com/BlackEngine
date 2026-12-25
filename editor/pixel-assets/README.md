# Pixel Studio built-in editor assets

Editor-only built-in palettes, brush kernels and sample sprites for the 2D pixel painting authoring tool (`src/editor/PixelStudio.wang`).

**Packaging boundary:** `editor/pixel-assets/` is never copied into a project's `assets/` folder or into runtime player builds. `tools/pixel-studio.ps1` and `src/tools/PixelStudioTool.wang` both refuse any output path containing an `assets` segment or `..`.

## Contents

- `catalog.json` — `pixel-studio-assets/1` manifest with `editor_only: true`, palette/brush kernel hashes (`ListHash`) and SHA-256 + byte size for every PNG.
- `palette_*.png` — 8 deterministic 16-colour swatch strips (128x16 RGBA): `pico8_like`, `endesga_inspired`, `monochrome`, `fire`, `ice`, `toxic`, `pastel`, `ui_neutral`.
- `brush_*.png` — 8 deterministic kernel previews: `dot`, `soft3`, `cross`, `diagonal`, `diamond`, `sparkle`, `blur5`, `noise`.
- `sprite_*.png` — 3 deterministic 16x16 RGBA sample sprites (`hero`, `warm`, `cool`), plus `sprite_*_preview.png` 64x64 scaled RGB views.

All colours and kernels are generated arithmetically in `src/editor/PixelStudio.wang`; no third-party palette or sprite data is copied.

## Rebuild and verify

```powershell
pwsh -NoProfile -File ./tools/pixel-studio.ps1 bake
pwsh -NoProfile -File ./tools/pixel-studio.ps1 validate
pwsh -NoProfile -File ./tools/test-pixel-studio.ps1
```
