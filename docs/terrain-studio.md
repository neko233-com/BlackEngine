# Terrain Studio — built-in 3D non-model heightfield/terrain authoring tool

Pure Wang editor-side terrain authoring model (`src/editor/TerrainStudio.wang`) plus headless CLI (`src/tools/TerrainStudioTool.wang`) and pwsh 7 wrapper (`tools/terrain-studio.ps1`). Terrain is a **Q16 heightmap + RGBA splat weight layer** authored directly in the engine; it does **not** produce GLB/FBX models. Large 3D models belong to vbuilder or the user's Blender MCP workflow.

Built-in sample assets live under `editor/terrain-assets/` and are **editor-only**: never packaged into runtime player builds, never written into a project `assets/` folder.

## Model

`TerrainDoc` fields: `ok`, `error`, `w`, `h`, `height: List<int64>` (Q16 `0..65535`, row-major), `splat: List<int64>` (RGBA weights `0..255`, 4 entries per cell), `seed`, `tile_size`, `erode_iterations`, `hash`. No top-level mutable globals; `--ownership` passes cleanly with the single-owner model. Every mutating operation is a `TerrainDoc` method with a same-named free-function facade.

- `New(w, h, seed, profile)` — 1..256 per side, ≤ 65536 cells; profiles `flat|hills|ridges|island|crater|canyon|dunes` built from deterministic integer value-noise/fbm (no wall clock, no RNG). Splat weights are derived deterministically from height: R = grass/lowland, G = rock, B = snow, A = sand/water.
- `Sculpt(doc, cx, cy, radius, strength, mode)` — modes `raise|lower|smooth|flatten|noise` with cubic falloff; `smooth` and `flatten` operate on a snapshot so results are order-independent.
- `Splat(doc, cx, cy, radius, channel, weight)` — paints RGBA weight channel `0..3` with `0..255` falloff blending.
- `Erode(doc, iterations)` — deterministic double-buffered thermal talus relaxation (0..32 iterations); conserves height approximately and increments `erode_iterations`.
- `HeightAt(doc, x, y)` — Q16 height (`0` out of bounds). `NormalAt(doc, x, y)` — `TerrainNormal { nx, ny, nz }` with Q16 unit components; full Q16 span maps to `tile_size / 8` world units per pixel.
- `FrameHash(doc)` — FNV-style hash recomputed over metadata + height + splat via `png.Xor32`.
- `HeightPngBytes()` — 8-bit grayscale RGBA PNG (`R=G=B=height>>8`, `A=255`) via `png.EncodeRgba`. `SplatPngBytes()` — RGBA splat PNG.
- `Preview(doc, img, x, y, w, h)` — shaded relief (integer lambert from Q16 normal) + splat tint onto an editor `image.Image`.
- `Export(doc, path)` — writes `terrain.json`, `height.png`, `splat.png` into `path`.
- `Validate(text)` — schema, dimension, value range and recomputed hash consistency check; returns a `TerrainDoc` with `ok`/`error` and restored buffers.
- `BuiltinPresets()` / `PresetDoc(preset)` — 8 deterministic editor-only named presets with tags: `meadow` (`hills`), `volcano` (`crater`), `valley` (`canyon`), `mesa` (`ridges`), `archipelago` (`island`), `snowpeak` (`ridges`), `desert` (`dunes`), `cavern` (`crater`), all 48x48 with 0..4 erosion iterations.

## `blackengine.terrain/1` format

`terrain.json` is a single JSON object:

```json
{
  "format": "blackengine.terrain/1",
  "version": 1,
  "w": 48, "h": 48,
  "seed": 1011,
  "tile_size": 64,
  "erode_iterations": 1,
  "height_encoding": "Q16",
  "hash": "855809305",
  "files": "height.png,splat.png",
  "height": [ ... w*h integers in 0..65535 ... ],
  "splat": [ ... w*h*4 integers in 0..255, RGBA order ... ]
}
```

`hash` is the decimal string of `FrameHash` over `[w, h, seed, tile_size, erode_iterations]` followed by `height` and `splat`. `Validate` rejects any size, range, format or hash mismatch. The two companion PNGs must have IHDR size `w x h` when checked by the CLI.

The baked editor catalog uses `terrain-studio-assets/1` with `editor_only: true`, 8 preset entries (name, profile, dimensions, seed, tags, hash, file refs) and a `files` array carrying `sha256` and `bytes` for all 32 generated files.

## Non-model and editor-only packaging boundaries

- **Non-model:** Terrain Studio writes heightfields, splat maps and shaded relief PNGs only. It never generates or references GLB/FBX meshes; large 3D models belong to vbuilder / user Blender MCP.
- **Editor-only:** `editor/terrain-assets/**` is owned by the editor. `tools/terrain-studio.ps1` (`Assert-EditorOnlyOutput`) and `src/tools/TerrainStudioTool.wang` (`ForbiddenPath`) reject any write path with an `assets` path segment (case-insensitive) or `..`, and the wrapper rejects symlink ancestors. Built-in samples are not copied by project packaging or runtime player builds. To use a sample in a game, copy the specific PNG into that project's assets explicitly as user content.

## Commands

```powershell
pwsh -NoProfile -File ./tools/terrain-studio.ps1 list
pwsh -NoProfile -File ./tools/terrain-studio.ps1 bake                       # default editor/terrain-assets
pwsh -NoProfile -File ./tools/terrain-studio.ps1 validate                   # default editor/terrain-assets/catalog.json
pwsh -NoProfile -File ./tools/terrain-studio.ps1 new -Profile dunes -Width 32 -Height 24 -Seed 9001 -OutDir build/my-terrain
pwsh -NoProfile -File ./tools/terrain-studio.ps1 validate -Json build/my-terrain/terrain.json
pwsh -NoProfile -File ./tools/terrain-studio.ps1 preview -Json build/my-terrain/terrain.json -Out build/my-terrain/preview.png
pwsh -NoProfile -File ./tools/test-terrain-studio.ps1
```

Direct Wang CLI: `../wang/target/release/wang run src/tools/TerrainStudioTool.wang -- catalog|bake|new|validate|preview ...`. All commands emit one-line JSON. The wrapper builds the native CLI through `Get-Wang` + `Invoke-BeBuildBin -RequireOwnership` (content-addressed incremental cache).

## Verification evidence

Gate on macOS (pwsh 7.7.1, `../wang/target/release/wang`), command `pwsh -NoProfile -File ./tools/test-terrain-studio.ps1`:

- `wang check --ownership` on 3 files (`src/editor/TerrainStudio.wang`, `src/tools/TerrainStudioTool.wang`, `tests/TerrainStudio.test.wang`): all `ownership: ok (single-owner model)`.
- `wang test tests/TerrainStudio.test.wang -j 1`: `result: 10 passed, 0 skipped, 0 failed, 10 total`.
- `wang test tests/TerrainStudio.test.wang -j 1 --native`: `native: 10 passed, 0 failed, 0 unsupported, 1 file(s)`.
- CLI gate: `list` (8 presets with tags), `bake` (32 files, 581355 bytes: 24 PNG + 8 JSON), `validate` (32 files / 8 presets), `new` (32x24 deterministic `dunes`, hash `2069520159`, identical height/splat SHA-256 on repeat), `validate` terrain (2 companion PNGs, size checked), `preview` (32x24 shaded relief PNG, 2396 bytes, valid PNG signature).
- Boundaries: wrapper rejects `project/assets` with `Refusing to write built-in editor-only terrain assets`; tool rejects with `editor-only assets cannot be written into a project assets/ path`.
- Integrity: tampering `meadow.preview.png` yields `sha256 mismatch`; tampering `hash` in `terrain.json` yields `terrain hash mismatch`.

Unverified: Windows and Linux hosts; visual GUI integration into Editor panels (this lane ships the pure model, built-in asset bake and headless CLI only).
