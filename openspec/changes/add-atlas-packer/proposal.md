## Why
`src/ui/Atlas.wang` only does row-based shelf packing on a single page with square cells and no padding/rotation/multi-page support. Production atlases need dense rectangle packing, deterministic manifests and clear rejection of invalid input.

## What Changes
- Add optional `src/ui/AtlasPack.wang`: MaxRects + Best Short Side Fit, multi-page, padding, border, optional 90-degree rotation, deterministic ordering and JSON manifest via `PackToJson`.
- Add optional `src/ui/AtlasImage.wang`: compose RGBA sprite bitmaps into transparent atlas pages, encode RGBA PNG pages (`Png.EncodeRgba`), and emit Spine 4.x atlas text accepted by `Spine43.AtlasLoad` (single page, unrotated subset, explicit error codes).
- Keep `src/ui/Atlas.wang` frozen contract untouched.
- Add `tests/AtlasPack.test.wang`, `docs/atlas-pack.md` and interface-lock section 4.4 entries.

## Impact
New files: `src/ui/AtlasPack.wang`, `src/ui/AtlasImage.wang`, `tests/AtlasPack.test.wang`, `tests/AtlasImage.test.wang`, `docs/atlas-pack.md`, openspec change. Additive change: new `Png.EncodeRgba` in `src/core/Png.wang`; `docs/interface-lock.md` gains entries. Existing signatures unchanged.

