# Image codecs (pure Wang)

BlackEngine ships pure-Wang, FFI-free image codecs for offline baking tools and
runtime verification. No Python, no host libjpeg/zlib.

## Deflate + Inflate (`src/core/Deflate.wang`, `src/core/Inflate.wang`)

- `Deflate.ZlibCompress(data: List<int64>) -> List<int64>` — RFC 1950 zlib
  stream using RFC 1951 fixed-Huffman blocks with LZ77 hash-chain matching
  (window 32 KiB, match length 3..258). Deterministic.
- `Inflate.ZlibDecompress(data: List<int64>, maxOutput) -> Inflated` — full
  decoder covering stored, fixed-Huffman and dynamic-Huffman blocks, bounded by
  `maxOutput`. `Inflated{ok, error, data}`.

## PNG (`src/core/Png.wang`)

- `Encode(w, h, rgb)` — RGB, stored DEFLATE (byte-cheap, no compression).
- `EncodeRgba(w, h, rgba)` — RGBA color type 6, stored DEFLATE.
- `EncodeRgbaCompressed(w, h, rgba)` — RGBA color type 6, adaptive per-row
  filtering (None/Sub/Up/Average/Paeth by minimum signed-byte cost) plus
  `Deflate.ZlibCompress`. Deterministic, typically 5-10x smaller than stored.

## JPEG (`src/core/Jpeg.wang`)

- `EncodeRgb(w, h, rgb, quality) -> List<int64>` — baseline sequential JFIF,
  YCbCr 4:2:0, standard luminance/chrominance quant tables scaled by quality
  (1..100), per-image canonical Huffman tables (max code length 16, all-ones
  code slot reserved per spec), 0xFF byte stuffing. Decodable by libjpeg,
  Pillow and browsers.

## Verification

- `tests/Deflate.test.wang` (VM + native): roundtrips empty, text, long runs,
  258-byte/32 KiB boundary, pseudo-random input, PNG-like pixels, determinism.
- `tests/PngCompressed.test.wang`: decodes the emitted PNG (chunk parse +
  `Inflate` + unfilter) back to exact RGBA pixels; determinism and compactness.
- `tests/Jpeg.test.wang`: SOF0/SOS/DHT/DQT markers, dimensions, determinism,
  non-multiple-of-16 edge sizes, single-symbol Huffman table safety.

## Consumers

- `BlackEngine/src/tools/AtlasBuild.wang` (atlas pages).
- `be-project-ChineseProductDesigner/tools/BakeMiniHd.wang`: HDA1 HD layer
  baking to 1280x720 mini-game pack (Lanczos-3 resample, opaque layers JPEG,
  transparent layers compressed PNG). Build natively for full-pack baking:
  `wang build tools\BakeMiniHd.wang -o build\bake_tool`, then run the emitted
  exe (`--only <layer>` for single-layer debug).