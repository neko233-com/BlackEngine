## 1. Implementation
- [x] 1.1 Add `src/ui/AtlasPack.wang`: PackItem/PackedRect/PackOptions/PackResult, PackOptionsNew/Pack/PackFind/PackUtilization/PackToJson, MaxRects BSSF, padding/border/rotation/multi-page, validation errors.
- [x] 1.2 Add `tests/AtlasPack.test.wang` with 10 cases (layout, spacing, rotation, pages, oversized, validation, empty, order independence, JSON, 120-item stress).
- [x] 1.3 Add `docs/atlas-pack.md` and register the module in `docs/interface-lock.md` section 4.4.
- [x] 1.4 Add `Png.EncodeRgba` (color type 6) and `src/ui/AtlasImage.wang`: SpriteBitmap/PageBitmap/AtlasBuild/AtlasTextResult, Compose (RGBA page blit, clockwise rotated mapping), PagePng, RegionName, SpineAtlasText.
- [x] 1.5 Add `tests/AtlasImage.test.wang` with cases (pixels, rotation mapping, multi-page, errors, determinism, PNG header, Spine43 AtlasLoad round trip, unsupported text rejection, named regions) and update docs/interface-lock entries.
- [x] 1.6 Add pure-Wang CLI `src/tools/AtlasBuild.wang` (builtin png_compressed decode, pack, compose, write pages/.atlas/.json, JSON report, typed errors) and `SpineAtlasTextNamed` custom region names; verified end-to-end on 3 temp PNGs (8x8 page: hero/enemy/dot placed, output page decoded back with expected pixels) and error path exit code 1.

## 2. Verification
- [x] 2.1 Interpreter and native runs of `tests/AtlasPack.test.wang`, plus `openspec validate --all --strict`. Evidence: `tools/be.ps1 test AtlasPack` -> vm 10/10, native 10/10 (9457 ms).
- [x] 2.2 Run interpreter and native tests for Png consumers after the Encode refactor.
- [x] 2.3 `tools/be.ps1 test AtlasImage` -> vm 9/9, native 9/9; `openspec validate add-atlas-packer --strict` valid.