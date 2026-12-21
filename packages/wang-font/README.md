# wang-font

English | [简体中文](README-CN.md)

TTF/OTF sfnt table directory parser.

## APIs

- `Parse` supports TTF, OTF and TTC signatures
- Reads `head` (unitsPerEm, indexToLocFormat), `hhea` (ascender/descender/lineGap/numHMetrics) and `maxp` (numGlyphs)
- Hex input API

## Test

```bash
wang test libraries/wang-font/tests/*.test.wang
wang test --native libraries/wang-font/tests/*.test.wang
```
