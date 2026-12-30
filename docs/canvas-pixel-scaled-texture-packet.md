# Explicit scaled Canvas texture packet (CPT2)

Wang1.0.11 (CWANG=0), BlackEngine >=0.5.0. Separate constructor
`CanvasNewPixelScaledTextureQuads(w,h)` and explicit
`CanvasPreparePixelScaledTexturePacket`. The prior ordinary Canvas,
CMP1, and one-to-one CPT1 constructor/API remain distinct; this owner
cannot publish the older packet formats. Existing one-to-four compatible
layers, 128 elements/64 particle effects,1024 quads and8192 slot visits,
target up to4096 dimensions. Texture inputs remain at most four unique
bound images (including hidden) ≤64×64 each and ≤65536 total straight
RGBA8 bytes. Integer full destination rect origin within ±1,000,000,
positive width/height1..4096; exact clipped destination offset inside
full rect, no tint, rotation, glyph, arbitrary transform or external
packet authority. Same BPI1, Canvas Layout/painter/hit and retained
quad-only metadata; no texture pin or CPU vertex DrawBatch in this mode.

Existing ordinary Batch scalar Q8 center sampling is now exposed via
checked `PictureSampleQ8` delegate for bounded sampling endpoints. The
existing premultiplied per-channel arithmetic is factored into one
scalar authority with checked `PicturePremultipliedChannel` delegate
(the ordinary raster still uses exactly its original arithmetic and
loop). At integer exact source texels, the existing Image.Blend branch
uses alpha0 skip, alpha255 plot, partial floor. Interpolated taps use Q8
weights times straight alpha; the existing premultiplied combined
numerator rounds once over denominator16711680. Hidden RGB contributes
zero when alpha zero. Particle nearest +127 remains its separate policy.
No second rasterizer or per-pixel allocation introduced.

## CPT2 wire (CPT1 unchanged)

Little-endian header48 same fields as CPT1 except magic CPT2 and stride64.
Record64 extends prior first48 carrier: for an image, the two offset
fields are clipped **destination** offsets; signed full destination X/Y
at48/52 and positive full width/height at56/60. For ordinary/particle
records extra fields zero, same sentinel and blend semantics. Visible
image table16 bytes per image (source width,height,payload-relative
offset,byte length) and exact detached contiguous straight RGBA8 source
bytes unchanged. Each image its own painter run. Logical max packet
48+64×1024+16×4+65536=131184 bytes; no max-volume test. Snapshot
copied after bounded admission and before retention; old frame/counters
preserved on refusal.

## Actual scoped qualification

Official Wang1.0.11 Apple ARM64 strict ownership zero diagnostics:
new CPT2/CPT1 997 functions/35 modules, old default original image990/35,
multilayer/scalable996/35, direct1007/36, prior quad1002/36.
New3 + isolated original default image1 + prior CPT1 3 + prior multilayer2
+ scalable2 + direct3 + quad3 each Source/native (34 actual executions),
all passed. Old default original `SourceChangesAndReorderingKeepFreshPixels`
from exact source Git blob 0fd9c20718123fe9c8ccd9c4d9cd11b78cae4ef1,
full preimage SHA-256241252ea27101a83d6b942d87acbe44b9db3ff830a8c599f971fcd0c4596251e,
isolated with required Red helper, four canonical imports and26 exact
qualified token spans only, all original assertions/literals preserved,
private derived test, no public original mutation. Existing image
replacement/reorder/cache/hidden recovery assertions pass. Prior CPT1
exact packet and floor RGB, multilayer/direct/mode witnesses retained.
Previously held linked WBC preparation remains separate, not rerun.

Two own real 8×8 ordinary CPU painter orders: one 3×2 source image to
5×4 full destination with left clip, mixed solid + alpha particle +
image = three records/runs. Independent exact 280-byte CPT2 packet and
complete ordinary RGB192 bytes for both orders; 4 exact texel and12
interpolated visits, 2 zero-alpha cases per image, hit1→0. Direct zero
vertices/batches vs separate ordinary12 vertices; one scanned particle
slot. Source/packet detachment, malformed bytes, source dimension,
fractional full rect, unresolved tint, fifth image, stale/record/scan
caps and wrong profile refusals; exact recovery. Hidden image has
no payload. Direct scaled metadata cap and scalar sampling controls.

| Order | CPT2 SHA-256 | Complete ordinary CPU RGB SHA-256 |
|---|---|---|
| image-top | 44e518ba129fe10a707aee4338598d3c6a763842d81419c037add357ab2da263 | af189fedc64d13c352822acd3db60d3440ae5cb14f21b0bab57cd671bc3a8359 |
| back-top | 6309b1f963f27f2d7217d408908fc130f16094619a4e370113d19930116087c5 | 689b2dbadaf45a02ea47cd182aef610811a0e133dde9055bdb361dc3445acfc2 |

Raw scoped actual receipt SHA-256
`4a9c60dc7540980a7421d12c703b7958ebb07acbeaa2b369bb54ec62b7862298`.
No GPU/provider for CPT2, general texture filtering/rotation/text,
default renderer deployment, cross-platform, allocation/throughput/FPS,
large stress or physical display claim. Existing separate CPT1 Metal
proof is its own scope.
