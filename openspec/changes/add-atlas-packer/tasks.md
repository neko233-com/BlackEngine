## 1. Implementation
- [x] 1.1 Add `src/ui/AtlasPack.wang`: PackItem/PackedRect/PackOptions/PackResult, PackOptionsNew/Pack/PackFind/PackUtilization/PackToJson, MaxRects BSSF, padding/border/rotation/multi-page, validation errors.
- [x] 1.2 Add `tests/AtlasPack.test.wang` with 10 cases (layout, spacing, rotation, pages, oversized, validation, empty, order independence, JSON, 120-item stress).
- [x] 1.3 Add `docs/atlas-pack.md` and register the module in `docs/interface-lock.md` section 4.4.
- [x] 1.4 Add `Png.EncodeRgba` (color type 6) and `src/ui/AtlasImage.wang`: SpriteBitmap/PageBitmap/AtlasBuild/AtlasTextResult, Compose (RGBA page blit, clockwise rotated mapping), PagePng, RegionName, SpineAtlasText.
- [x] 1.5 Add `tests/AtlasImage.test.wang` with 8 cases (pixels, rotation mapping, multi-page, errors, determinism, PNG header, Spine43 AtlasLoad round trip, unsupported text rejection) and update docs/interface-lock entries.

## 2. Verification
- [x] 2.1 Interpreter and native runs of `tests/AtlasPack.test.wang`, plus `openspec validate --all --strict`. Evidence: `tools/be.ps1 test AtlasPack` -> vm 10/10, native 10/10 (9457 ms); `openspec validate add-atlas-packer --strict` valid; repo-wide `validate --all --strict` 90/91 with only pre-existing `asset-guid-refactor` warning untouched.
- [x] 2.2 Run interpreter and native tests for Png consumers after the Encode refactor.
