## Why
Round out the engine's runtime capabilities across texture compression (BC7/ASTC/ETC2 alpha), oriented trail rendering, Unity-grade dynamic text animation, native crisp TTF text with runtime regional font hot-swap, an optional i18n package with dependency declarations, and machine-readable Wang dependency graph output. None of these may regress existing legacy paths or overstate unverified GPU/device support.

## What Changes
- BC7: decode all modes 0–7, explicit mode 0–7 encoders, legacy mode 5/6 best-of selector plus all-mode optimal selector, alpha-aware `TexturePack` cooking and mip chain.
- ASTC: RGBA least-squares single-partition encoder supporting grids 4×4/4×3/3×4/4×2/2×4/3×3/2×3/3×2 with alpha, existing full LDR/HDR decode coverage retained; `TexturePack` accepts ASTC alpha.
- ETC2: 4-mode/extended T-H-planar encoder selection plus EAC alpha/RGBA8 ETC2_EAC encode/decode; `TexturePack` writes `0x9278` for non-opaque and `0x9274` for opaque input; punch-through encoding remains out of scope.
- TrailRibbon: additive oriented ribbon geometry/rasterizer with miter clamp, taper/fade, capacity reuse and PNG evidence; legacy Trail draw path unchanged.
- TextAnimation: add `[fadeout]`, `[scale]`, `[slide]`, `[jitter]`, `[rainbow]`, `[uppercase]`, `[lowercase]`, word/glyph/complete milestones, `age`/`revealProgress` telemetry, expanded tests.
- DynamicFont (`src/ui/DynamicFont.wang`): runtime TrueType `glyf` and OpenType CFF1 (`CFF ` Type 2 charstrings, subroutines/bias, flex, CID FDArray/FDSelect, cubic-to-quadratic conversion) parser, cmap 4/12 mapping, anti-aliased glyph cache, GPOS `kern` PairPos 1/2 + Extension 9 kerning, GSUB `liga`/`rlig` ligature substitution (type 4 + Extension 7) with cluster/glyph-id layout and drawing; no prebaked static atlas. Player/Editor hosts expose optional dynamic text layers.
- FontHotLoader (`src/ui/FontHotLoader.wang`): transactional regional font store with locale stacks, per-char fallback, revision/checksum rejection and rollback, same-face GSUB ligatures and GPOS kerning during text draw.
- `packages/i18n` (`blackengine-i18n` 0.1.0): pure-Wang optional localization catalog, placeholders/escapes, plural rules, transactional reload, font descriptor book/bindings; zero engine/IO dependencies.
- Dependency graph JSON: document Wang's `package-graph --json` and add `tools/package-graph.ps1` + `be deps` strict validation wrapper and acceptance test.

## Capabilities
### New Capabilities
- `texture-compression-completion`: BC7/ASTC/ETC2 capability boundaries, alpha cooking and oracle evidence.
- `trail-ribbon`: oriented trail geometry/raster acceptance.
- `dynamic-text-i18n`: TextAnimation expansion, dynamic TTF text, runtime font hot-load, i18n package.
- `dependency-graph-json`: validated Wang dependency graph output and tooling.

## Impact
Optional pure-Wang engine modules, optional packages, tools, tests, docs and `docs/interface-lock.md` signature appendices. GPU hardware decode, real mobile/console hosts, ETC2 punch-through and remaining ASTC multi-partition/dual-plane/large-grid encode modes remain explicitly unverified/not implemented; GPOS `kern` kerning, GSUB `liga`/`rlig` ligatures and CFF1 outlines are implemented, while CFF2/`seac`/GSUB contextual-mark/single-multiple/RTL/variable-color shaping remains outside the dynamic-font scope.
