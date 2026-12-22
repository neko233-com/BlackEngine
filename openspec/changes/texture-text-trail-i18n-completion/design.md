## Context
Texture cooking originally only encoded BC7 mode 6 sanitised vectors and ASTC void extent. This change extends existing modules additively rather than fork new ones, preserves legacy `Text.wang`/`FontAtlas.wang` and `TrailDrawInto`, and keeps new packages dependency-free where possible.

## Decisions
- BC7 tables are extracted pure-Wang tables in `src/core/TextureBc7Tables.wang`; all-mode decoder validated against temporary external oracle vectors (never committed). Encoders cover modes 0–7 (explicit per-mode entry points), legacy mode 5/6 best-of selector plus all-mode optimal selector; non-opaque input never drops alpha.
- ASTC encoder uses farthest-pair initial endpoints plus three least-squares RGBA refinements, single partition/plane LDR for weight grids 4×4/4×3/3×4/4×2/2×4/3×3/2×3/3×2 selected by decoded squared error; decoder retains full partition/dual-plane/HDR paths. `TexturePack` applies premultiplied alpha mip downsampling for BC7/ASTC; ETC2 emits EAC alpha (`0x9278`) for non-opaque input.
- ETC2 encodes opaque blocks across individual/differential and extended T/H/planar modes with deterministic lowest-error selection; EAC alpha blocks and RGBA8 ETC2_EAC encode/decode are implemented. Punch-through encoding remains out of scope.
- DynamicFont parses `glyf`-outline TrueType and OpenType CFF1 (`CFF ` Type 2 charstrings with INDEX/DICT/local+global subroutines/bias, hint masks, CID FDArray/FDSelect 0/3, cubic-to-quadratic 8-piece conversion) via `fs.read_byte_buf`; glyph outlines and anti-aliased bitmaps are cached per font object with no mutable globals. GPOS `kern` feature PairPos format 1/2 plus Extension type 9 supplies horizontal xAdvance kerning (cached per glyph pair), and GSUB `liga`/`rlig` LigatureSubst format 1 (lookup type 4 + Extension type 7, Coverage 1/2, up to 16 components) substitutes ligatures in `DynamicFontLayout` and same-face `FontStoreDrawText`; ligature clusters keep input text in `ch`, draw/advance/kerning by actual `glyphId`, and line wraps/newlines/font switches/missing chars reset the adjacent context. `CFF2`, `seac` composition, contextual/mark/other GSUB lookup types, RTL/BiDi and colour/variable tables are outside scope (documented boundary).
- FontHotLoader keeps replacement transactional: parse + checksum + revision checks happen before swapping; failures keep old face. Locale stacks fall back by parent tag then default then registration order; Player/Editor hosts embed `FontStore` with opt-in text layers whose absence leaves legacy frame output unchanged.
- `packages/i18n` has no engine/window/filesystem dependency; `FontBook` holds descriptors/bindings only. Engine hosts connect `FontResolveChar` output to `FontStoreLoad`.
- Dependency graph output is owned by Wang CLI (`wang package-graph --json`); BlackEngine wrapper only validates strict JSON and references without evaluating project code.

## Risks
- External oracle binaries/tools remain temp-only; CI cannot rerun oracle comparisons without them. Decoder mode coverage is anchored by recorded vectors in tests.
- Interpreter raster timing is slow on large real TTF fonts (~40 s for the stress test), native is ~2 s; tests avoid excessive sizes.
- GPU hardware paths (BC7/ASTC sampling, text atlas upload) remain unverified on this macOS host.

## Migration
All changes additive; existing signatures kept. See `docs/interface-lock.md` "2026-12-21" section for new public APIs.
