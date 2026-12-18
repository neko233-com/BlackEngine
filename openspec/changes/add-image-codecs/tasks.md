## 1. Implementation
- [x] 1.1 Add `src/core/Deflate.wang` (`ZlibCompress`, fixed Huffman + LZ77 hash chains, byte-cost 0xFF safe).
- [x] 1.2 Add `src/core/Inflate.wang` (`ZlibDecompress` stored/fixed/dynamic blocks, bounded output).
- [x] 1.3 Add `Png.EncodeRgbaCompressed` in `src/core/Png.wang` (adaptive None/Sub/Up/Average/Paeth filters + Deflate).
- [x] 1.4 Add `src/core/Jpeg.wang` (`EncodeRgb`, JFIF baseline 4:2:0, quality-scaled quant tables, canonical Huffman tables with reserved all-ones slot).
- [x] 1.5 Add `tests/Deflate.test.wang`, `tests/PngCompressed.test.wang`, `tests/Jpeg.test.wang`.
- [x] 1.6 Add `docs/image-codecs.md`.

## 2. Verification
- [x] 2.1 `tools/be.ps1 test Deflate` -> vm 7/7, native 7/7.
- [x] 2.2 `tools/be.ps1 test PngCompressed` -> vm 2/2, native 2/2.
- [x] 2.3 `tools/be.ps1 test Jpeg` -> vm 4/4, native 4/4.
- [x] 2.4 `openspec validate add-image-codecs --strict --no-interactive` valid.