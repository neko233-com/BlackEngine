# Explicit bounded scalable Canvas pixel profile

Wang 1.0.11 (CWANG=0), BlackEngine >=0.5.0. Constructor-only opt-in
`CanvasNewPixelQuadsBounded(w,h)` uses the existing Canvas, BPI1 admission,
direct CMP1 packet, quad-only retained Batch, painter and hit authorities.
No change to default Canvas allocation behavior, draw/vertex API or mode.
Existing `CanvasNewPixelQuads` and `BatchNewMode(true)` retain their tiny
64×64 / 64 quads / 512 slots profile. The new fixed bounded profile
admits dimensions 1..4096, at most1024 quads and8192 scanned slots per
requested frame, still one layer at unit scale/origin zero, no more than
128 elements/64 particle effects, the same integer clipped opaque ordinary
and alpha/additive particle cohort. It refuses invalid dimensions prior to
layout or BPI frame allocation, over-budget requests before retaining, and
direct retained cursor before a further write. Maximum used CMP1 packet
40+32×1024=32808 bytes; BPI1 and wire format unchanged. No textures, glyphs,
models, arbitrary transforms, general Canvas renderer or provider introduced.

## Actual scoped test

Official Wang 1.0.11 Apple ARM64 strict ownership zero diagnostics: new
975 functions/35 modules, prior direct986/36, prior quad981/36.
New2 + prior direct3 + prior constructor/quad3 each Source/native,
16 total actual cases, zero failures/skips/unsupported within these modes.
Previously held linked WBC preparation is not retried or claimed.
Independent integer Python oracle and actual Canvas painter verify:

- Two real 128×64 mixed sibling orders: 128 quads (126 particles plus two
  ordinary), four ordered runs, 128 pool slot visits. Each detached direct
  packet is4136 bytes; actual ordinary CPU complete RGB24576 bytes matches
  the independent hash. Actual hit1→0, direct 0 CPU vertices and batches
  vs 512 ordinary CPU vertices (counts for these tiny fixtures only).
- Record and scan caps127 refuse this full128 cohort; requests1025/8193,
  stale frame, and old tiny caps refuse, with prior frame/quad/counter
  witnesses unchanged. Subsequent valid reordered frame matches oracle.
- Virtual 1920×1080 layout and clipped104-byte packet (two records), no
  full-HD framebuffer allocation, raster, GPU or physical capture. Invalid
  dimension4097 and legacy tiny dimension128 refuse before batch publication.

| Order | CMP1 SHA-256 | Complete ordinary CPU RGB SHA-256 |
|---|---|---|
| front | 41c0f69adc69eaceeead94d0221c23fc9ae5c58b1b83e6c9d43b362aa507b266 | 07d6fb9f741ed556b9e91c43c791a09c06cdb7ed55738efe48f73e654f6415d5 |
| back | 3a9022d3fd221ef5dd742c23f98270c0cdd7e0704275fae79b71e270dc6049d1 | 61ea644ad3d07b10791adff5022d41de0aa678c0faba105b63d4443d19e66374 |

Virtual packet SHA-256 3b0514a26885918e34ae0cd232121f74d161bc03cc1bfdaf7433de87a419bf03.
Raw scoped actual receipt SHA-256
`99e24d2d4fac29fa929198aba892dbf078c838d793a41f37c810a110cdbb7f79`.
The numeric profile maxima are logical admission bounds, not actual maximum
stress tests. No full-HD/4K actual image, FPS, throughput, allocation/RSS,
large workload, new GPU proof, deployment, physical display or default
renderer claim. Prior separate tiny Metal developer proof remains its own scope.
