## Why
Offline asset baking tools need real PNG/JPEG writing (mini-game packs are
size-bounded) without Python/Pillow or host libraries. The engine only had a
stored-block PNG encoder and no compression/decoder, so baked PNGs were huge
and opaque layers could not be JPEG.

## What Changes
- Add `src/core/Deflate.wang`: pure-Wang zlib compressor (fixed Huffman + LZ77).
- Add `src/core/Inflate.wang`: pure-Wang zlib decoder (stored/fixed/dynamic), bounded output.
- Extend `src/core/Png.wang`: `EncodeRgbaCompressed` with adaptive row filters + Deflate.
- Add `src/core/Jpeg.wang`: baseline JFIF JPEG encoder (YCbCr 4:2:0, optimized Huffman).
- Add tests `Deflate`, `PngCompressed`, `Jpeg` and `docs/image-codecs.md`.

## Impact
Additive engine core modules; existing `Png.Encode`/`EncodeRgba` byte output unchanged. Game tool `tools/BakeMiniHd.wang` consumes these modules; `tools/bake_mini_hd.py` is deleted.