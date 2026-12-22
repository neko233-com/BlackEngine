## ADDED Requirements

### Requirement: Text animation effects and milestones
The text-animation package SHALL support fade-out, scale, slide, jitter, rainbow and case conversion tags, expose glyph age and reveal progress, and publish ordered glyph/word/complete milestones queryable by tick.

#### Scenario: Milestone query
- **WHEN** a component with typewriter pacing is queried at a tick
- **THEN** `NextMilestone` returns the first milestone strictly after that tick and `MilestonesAtOrBefore` counts leading milestones at or before it

### Requirement: Runtime dynamic TrueType and CFF text
The engine SHALL parse TrueType `glyf` and OpenType CFF1 (`CFF ` Type 2 charstrings) fonts at runtime from raw bytes, map Unicode scalars through cmap format 4/12, rasterize anti-aliased glyph bitmaps on demand with caching, lay out wrapped text, and draw into an image without a prebaked static atlas.

#### Scenario: Real font rendering
- **WHEN** Noto Sans SC and Noto Serif SC TTF and STIX General CFF OTF are loaded and mixed Latin/CJK text is drawn
- **THEN** glyph bitmaps contain partial-coverage alpha values, repeated runs produce identical image hashes, CFF cubic curves convert to quadratic outlines with matching bbox/glyph ids/advances, and missing glyphs fall back to `?` while counting misses

### Requirement: GPOS kerning
The dynamic font SHALL parse the GPOS `kern` feature lookup list (PairPos format 1/2, Coverage format 1/2, ClassDef format 1/2, Extension lookup type 9) and apply `xAdvance` pair adjustments in font layout and same-face font-store drawing, resetting at line and font boundaries.

#### Scenario: Kerning pair adjustment
- **WHEN** Noto Sans SC lays out `AV` at size 100 and Noto Serif SC reports the `AV` pair
- **THEN** `DynamicFontKerning` returns `-18` and `-118` font units respectively, the second placed glyph x equals the first advance plus `DynamicFontKerningPx`, and the rendered image differs from unkerned manual placement while matching `FontStoreDrawText`

### Requirement: GSUB ligature shaping
The dynamic font SHALL parse the GSUB `liga` and `rlig` features (LigatureSubst format 1, lookup type 4 and Extension type 7, Coverage format 1/2) and substitute matching glyph sequences in layout and same-face font-store drawing, drawing and advancing by the resulting glyph id.

#### Scenario: Standard Latin ligatures
- **WHEN** Noto Sans SC lays out `fi`, `ffi` and `ffl`, and Noto Serif SC lays out `fi` and `ffl` at size 100
- **THEN** each run contains one glyph with the cluster string in `ch` and glyph ids `29617`/`29619`/`29620` (Sans) and `29642`/`29645` (Serif), drawing uses `DynamicFontBitmapGid`, newlines prevent substitution, and `FontStoreDrawText` output matches the direct dynamic-font render hash

### Requirement: Transactional regional font hot load
The font store SHALL resolve locale fallback stacks with per-character font coverage fallback and SHALL reject stale revisions, checksum mismatches, missing files and malformed fonts without replacing the previous face.

#### Scenario: Failed hot replacement
- **WHEN** a newer revision points to malformed bytes or carries the wrong checksum
- **THEN** loading fails and the previous face, revision and checksum remain active

### Requirement: Optional i18n package
`packages/i18n` SHALL remain a standalone pure-Wang package providing catalogs, placeholder formatting, plural selection, transactional message and font-descriptor reloads, and regional font stack resolution without depending on the engine or filesystem.

#### Scenario: Path dependency consumption
- **WHEN** a consumer declares `i18n = { path = "../i18n" }`
- **THEN** `wang package-graph` reports `blackengine-i18n`, `wang check` resolves its exports, and its tests pass on VM and native
