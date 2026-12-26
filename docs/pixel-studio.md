# Pixel Studio — built-in 2D pixel painting authoring tool

Pure Wang editor-side RGBA sprite editor (`src/editor/PixelStudio.wang`). Built-in palettes, brush kernels and sample sprites live under `editor/pixel-assets/` and are **editor-only**: never packaged into runtime player builds and never written into a project `assets/` folder.

Project authors can open Assets → Project Studio or run `be editor inspect PROJECT studio` to draw PNG and SVG icons or edit a composite Aseprite frame. The [project recipe API](agent-cli.md#在项目内绘制图标和地图) exports authored pixels separately from the built-in sample catalog.

## Model

`PixelDocument` holds `w`, `h`, `frames: List<List<int64>>` (RGBA8, 4 bytes per pixel, top row first), `palette`, `frame_index`, `dirty`, `error`, plus bounded undo/redo frame snapshots (24 steps). Every mutating operation is a method on `PixelDocument` with a same-named free-function facade, so strict `--ownership` (single-owner, `E_BORROW_WRITE` / `E_BORROW_ESCAPE`) passes cleanly with no top-level mutable globals.

- `New(w, h)` — 1..1024 per side, ≤ 1048576 pixels; transparent blank RGBA frame, default `pico8_like` palette.
- `Resize(w, h)` — nearest-neighbour resample of every frame, pushes undo.
- `SetPixel(x, y, color, alpha)` / `GetPixel(x, y)` — `color` is packed RGB24 (`0xRRGGBB`); `GetPixel` returns packed RGBA32 (`0xRRGGBBAA`); alpha < 255 composites over destination (`RgbaRedOf` / `RgbaGreenOf` / `RgbaBlueOf` / `AlphaOf` decode RGBA32).
- `Brush(x, y, size, color, alpha, mode)` — `pencil` (square of side `size`), `eraser` (reduces alpha), `line` (`(x,y)` to `(x+size-1,y+size-1)`), `rect` (square outline of side `size` at top-left `(x,y)`), `fill` (4-connected bounded flood fill over RGBA target; iteration cap `w*h`). `BrushLine`, `BrushRect` take exact endpoints; `StampBrush` applies a `PixelBrush` kernel.
- `AddFrame`, `RemoveFrame`, `SelectFrame`, `Undo`, `Redo`, `FrameHash` (FNV-1a over current frame RGBA via `png.Xor32`).
- `EncodePng` / `ExportPng(path)` — `png.EncodeRgba` + `Sys.FsWriteByteBuf`; `FrameRgba` / `LoadFrame` for host interop.
- `DrawPreview(img, x, y, scale)` — nearest-neighbour alpha-blended preview onto `image.Image` (RGB8 editor canvas).
- `BuiltinPalettes()` — 8 deterministic 16-colour palettes (0xRRGGBB), generated arithmetically: `pico8_like`, `endesga_inspired`, `monochrome`, `fire`, `ice`, `toxic`, `pastel`, `ui_neutral`.
- `BuiltinBrushes()` — 8 deterministic kernels with weights 0..255: `dot` (1x1), `soft3`, `cross`, `diagonal`, `diamond`, `sparkle`, `blur5`, `noise`.
- `BuiltinSprites()` — 3 deterministic 16x16 RGBA sample sprites: `hero`, `warm`, `cool`.

`ImportPng` is intentionally not part of the pure core module (which imports only `../core/Image.wang` and `../core/Png.wang`); PNG decoding is provided by `src/core/PngDecode.wang` in the CLI `paint` subcommand.

## Editor-only packaging boundary

`editor/pixel-assets/` is owned by the editor, not by any game project. Both `tools/pixel-studio.ps1` (`Assert-EditorOnlyOutput`) and `src/tools/PixelStudioTool.wang` (`ForbiddenPath`) reject any path containing an `assets` segment (case-insensitive) or `..`, and the wrapper rejects symlink ancestors. Built-in assets are never copied by project packaging or runtime player builds. To use a sample in a game, copy the specific PNG into that project's assets explicitly as user content.

## Commands

`tools/pixel-studio.ps1` builds the native CLI via `Get-Wang` + `Invoke-BeBuildBin` (cached, `--require-ownership`) and emits one-line JSON:

```powershell
pwsh -NoProfile -File ./tools/pixel-studio.ps1 list
pwsh -NoProfile -File ./tools/pixel-studio.ps1 bake                    # default editor/pixel-assets
pwsh -NoProfile -File ./tools/pixel-studio.ps1 validate               # default editor/pixel-assets/catalog.json
pwsh -NoProfile -File ./tools/pixel-studio.ps1 new -Out build/new.png -Width 24 -Height 24 -Palette ice
pwsh -NoProfile -File ./tools/pixel-studio.ps1 demo -Out build/demo.png -Variant warm
pwsh -NoProfile -File ./tools/pixel-studio.ps1 preview -Out build/demo.png
```

Direct Wang CLI (`wang run src/tools/PixelStudioTool.wang -- ...`) also supports `paint <in.png> <out.png>` (PNG decode -> `PixelDocument` -> re-encode roundtrip) and `inspect <file.png>` (PNG signature, IHDR size, SHA-256).

`bake` writes `catalog.json` (`pixel-studio-assets/1`, `editor_only: true`) plus 22 PNG previews (8 palette strips, 8 brush kernels, 3 sample sprites + 3 scaled previews). Each file entry carries `sha256` and `bytes`; palettes and brushes also carry `ListHash` kernel/colour hashes. `validate` checks schema, counts, kernel hashes, referenced previews, PNG signature bytes and SHA-256 of every file.

## Verification evidence

Gate: `pwsh -NoProfile -File ./tools/test-pixel-studio.ps1` on macOS (pwsh 7.7.1, sibling `../wang/target/release/wang`):

- `wang check --ownership`: 3 files (`src/editor/PixelStudio.wang`, `src/tools/PixelStudioTool.wang`, `tests/PixelStudio.test.wang`) — all `ownership: ok (single-owner model)`.
- `wang test tests/PixelStudio.test.wang -j 1`: `result: 10 passed, 0 skipped, 0 failed, 10 total`.
- `wang test tests/PixelStudio.test.wang -j 1 --native`: `native: 10 passed, 0 failed, 0 unsupported, 1 file(s)`.
- CLI gate: `list` (8 palettes / 8 brushes / 3 sprites), `bake` (22 PNG files, 181424 bytes), `validate` (22 files), `new` (128x40 PNG with palette strip, 20588 bytes), `demo` (deterministic 24x24 PNG), `preview` (signature + IHDR + SHA-256), PNG signature bytes and non-empty output checked on every generated file.
- Packaging boundary: wrapper rejects `build/pixel-studio-gate/project/assets` (`Refusing to write built-in editor-only pixel assets`), tool rejects with `editor-only assets cannot be written into a project assets/ path`.
- Integrity: tampering one byte in `palette_fire.png` makes `validate` fail with `sha256 mismatch`.

This gate covers the core model and sample CLI. The project workflow has a separate gate in `editor/tools/test-project-studio.ps1` and a native UI probe in `editor/tests/ProjectStudioProbe.wang`.
