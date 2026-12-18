## Why
`src/ui/Atlas.wang` only does row-based shelf packing on a single page with square cells and no padding/rotation/multi-page support. Production atlases need dense rectangle packing, deterministic manifests and clear rejection of invalid input.

## What Changes
- Add optional `src/ui/AtlasPack.wang`: MaxRects + Best Short Side Fit, multi-page, padding, border, optional 90-degree rotation, deterministic ordering and JSON manifest via `PackToJson`.
- Keep `src/ui/Atlas.wang` frozen contract untouched.
- Add `tests/AtlasPack.test.wang`, `docs/atlas-pack.md` and interface-lock section 4.4 entries.

## Impact
New files only: `src/ui/AtlasPack.wang`, `tests/AtlasPack.test.wang`, `docs/atlas-pack.md`, `docs/interface-lock.md`, openspec change. No existing module signatures change.
