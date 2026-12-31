# Maintainer-only CPT3 mixed texture/glyph Metal proof

This separate, explicitly opted-in experiment consumes the existing detached `CanvasPreparePixelMixedTextureGlyphPacket` output, not a default renderer or a CPU readback of a user screen. It is pinned to BlackEngine source `99489f2483bc55a2c82d7f4fe703c708c642b2b7` (tree `d084b7155e5ae1852ddbab218d7ad760181a52c1`) and official Wang 1.0.11. The two own synthetic 16×12 fixtures are the existing CPT3 test art in opposite sibling painter orders. Each exact 352-byte packet and complete 576-byte RGB reference matches both the independent integer Python oracle and the separate normal Canvas CPU renderer; stock hit/top and below indices are 3/1 and 1/3 respectively. No new glyph/font layout or texture sampling rules are introduced.

## Offscreen execution

- `CanvasMixedTextureGlyphEmit.wang` emits the stock direct mixed packet and independently rendered ordinary RGB for the two fixtures.
- The host rejects unexpected packet size, full SHA, table/record geometry, masks, image extents/payload or shader identities before obtaining a Metal device. Four same-size tamper controls (glyph mask, image payload, existing scaled texture shader, new glyph shader) each actually exit 2 before device output.
- Existing `ParticleInstances.metal` renders the ordinary and particle instances unchanged. Existing `TextureScaled.metal` performs the existing integer Q8 scaled-image floor/interpolated premultiplied policy unchanged. The narrow added `GlyphMask.metal` overwrites opaque ink only for the on bits of the existing 5×7 mask. It does not shape or rasterize a font. Compute passes ping-pong two tracked RGBA8Unorm render textures; the exact RGBA8Uint source image is separately bound. The host encodes four runs in caller painter order (two instances, one image pass and one glyph pass), fences, then copies to a row-padded readback buffer. No CPU rendering fallback in the Metal host.
- An independent no-op byte roundtrip covers all 256 byte values in each of the image and glyph compute kernels (768 RGBA bytes each), including padding and terminal fence.

Actual first-attempt Apple M4 own offscreen result: Wang strict ownership zero (1042 functions, 35 modules); both 16×12 complete RGB buffers exact (zero mismatches and max delta zero), all alpha bytes and row padding exact, all fences completed, both 256-value roundtrips exact. See `ActualReceipt.json` for the immutable source, raw hash custody and exact terminal output. This does not establish a general GPU backend or WebGL/physical display support, GPU throughput, frame rate, allocation or production performance. It does not change the default engine, product source, existing shaders, native/core IDs, or any provider. The experiment copies the tiny target across compute passes; no batching/performance advantage is inferred.

## Reproduce on an appropriate maintainer Mac

Run with standard (non-optimized) Python, the Apple ARM64 Metal SDK, an exact official Wang executable and a fresh caller-owned absent output path:

```sh
python3 experiments/CanvasPixelPreview/MixedTextureGlyphMetal/VerifyCanvasMixedTextureGlyphMetal.py \
  --repo-root . --wang /absolute/path/to/official/wang \
  --output /absolute/path/to/fresh-output --run-own-metal
```

The verifier pins the exact source closure, checks load, compiles the isolated native host, performs the independent CPU packet/pixel check and pre-device tamper tests, then runs the real offscreen Metal fixture. A missing SDK/device or any byte mismatch fails closed. This experiment is not imported by or required for ordinary Wang builds, and does not access the desktop, a window, or capture provider.
