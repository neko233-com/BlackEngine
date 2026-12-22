## 1. Texture compression
- [x] 1.1 BC7 all-mode decoder tables and mode 5/6 RGBA encoders with best-of selection; oracle vectors and external mode-5 vector tests pass VM + native.
- [x] 1.2 ASTC alpha-capable least-squares 4×4 encoder; `TexturePack` BC7/ASTC alpha cooking with premultiplied mips; ETC2 non-opaque explicit rejection.
- [x] 1.3 Document status and boundaries in `docs/texture-compression.md`.
- [x] 1.4 Implement BC7 encode modes 0–4/7 (6 new APIs, oracle-matched vectors in `tests/TextureBc7Encoders.test.wang` 2/2 including all-mode optimal selector), ETC2 EAC alpha/RGBA8 blocks and T/H/planar extended encoders (`tests/TextureEtc2.test.wang` 11/11, detex oracle match), ASTC single-partition weight grids 4×4/4×3/3×4/4×2/2×4/3×3/2×3/3×2 (`AstcEncodeBlockGridRgba`, `tests/TextureAstc.test.wang` 27/27, astcenc 5.0 decode byte-match), and ETC2 alpha cooking in `TexturePack` (`tests/TexturePack.test.wang` 9/9); all VM + native.
- [ ] 1.5 Hardware GPU decode/upload verification for BC7/ASTC/ETC2 on Windows/Android/iOS (external hardware unavailable on this host).

## 2. Trail ribbon
- [x] 2.1 Additive `TrailRibbon` geometry/rasterizer with miter clamp, taper/fade, fixed capacity reuse; 9 tests pass VM + native; PNG evidence.
- [x] 2.2 Document APIs and limits in `docs/trail-ribbon.md`.

## 3. Text animation, dynamic TTF, hot-load and i18n
- [x] 3.1 Expand TextAnimation tags/milestones/telemetry; `Component.test.wang` 7/7 and `Extended.test.wang` 9/9 VM + native.
- [x] 3.2 Native dynamic font parser/rasterizer/layout/draw `src/ui/DynamicFont.wang`; 9 combined tests VM + native (including glyf + CFF1, GPOS kerning and GSUB ligatures).
- [x] 3.3 Transactional regional font store `src/ui/FontHotLoader.wang` with locale stacks and rollback; tests VM + native.
- [x] 3.4 Optional `packages/i18n` dependency package; 11 tests VM + native; path dependency consumer verified.
- [x] 3.5 Document in `docs/dynamic-font.md`, `assets/fonts/README.md`, `packages/i18n/README.md`.
- [x] 3.6a Integrate dynamic text/font hot-load into Player and Editor hosts (`Surface`/`EditorState` embed `FontStore`, locale stack switching, opt-in text layers, transactional hot reload rollback; `tests/FontHostWiring.test.wang` 2/2 VM+native).
- [x] 3.6b Implement GPOS `kern` feature PairPos format 1/2 (Coverage 1/2, ClassDef 1/2) and Extension lookup type 9 in `DynamicFont`, apply kerning in `DynamicFontLayout` and same-face `FontStoreDrawText`; `DynamicFontKerning/KerningPx/HasKerning/KerningLookupCount`; `tests/DynamicFont.test.wang` 7/7 VM+native (Noto Sans `AV=-18`/`To=-76`, Noto Serif `AV=-118`, pixel/hash/Store checks).
- [x] 3.6c Implement GSUB `liga`/`rlig` ligature substitution (LigatureSubst format 1, lookup type 4 + Extension type 7, Coverage 1/2, up to 16 components) in `DynamicFont` and same-face `FontStoreDrawText`; cluster `ch` + actual `glyphId`, `DynamicFontBitmapGid/AdvanceGidPx/MatchLigature/HasLigatures/LigatureLookupCount`; `tests/DynamicFont.test.wang` 8/8 VM+native (Noto Sans `fi=29617`/`ffi=29619`, Noto Serif `fi=29642`/`ffl=29645`, newline split, glyphId draw, Store hash equality).
- [x] 3.6d Implement OpenType CFF1 outlines in `DynamicFont`: CFF INDEX/DICT parser, Type 2 charstrings (lines, cubic families, flex, subroutines with bias, hint masks, endchar), CID FDArray/FDSelect 0/3, cubic-to-quadratic outline conversion; `DynamicFontIsCff`; `tests/DynamicFont.test.wang` 9/9 VM+native with STIXGeneral.otf (`A` outline/bitmap/PNG, `fi=2302`, `AV=-83`, Store parity).
- [ ] 3.6e Implement remaining shaping (CFF2 outlines, `seac` composition, GSUB contextual/chaining/mark/single/multiple substitution, mark/context GPOS, RTL/BiDi, variable/color glyphs) and external window/GPU atlas upload (out of scope on this host).

## 4. Dependency graph JSON
- [x] 4.1 Document `wang package-graph --json` formats.
- [x] 4.2 Add `tools/package-graph.ps1`, `be deps`, `tools/test-package-graph.ps1` (25 assertions pass).
- [x] 4.3 Document in `docs/package-graph.md`.

## 5. Docs and contracts
- [ ] 5.1 Validate the OpenSpec change with the `openspec` CLI (`openspec` is not installed on this host); docs and interface-lock updated manually.
