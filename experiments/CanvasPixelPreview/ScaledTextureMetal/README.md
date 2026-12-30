# Own synthetic CPT2 exact scaled Q8 Metal proof

Developer-only, not imported by engine. Wang1.0.11 (CWANG=0),
BlackEngine >=0.5.0, exact public CPT2 source
`03fbc736dca63f0d13c8fefb48e950ee382fa4f7`. Explicit scaled Canvas
producer returns detached CPT2 directly, ordinary CPU Canvas produces
separate RGB reference; independent exact integer Python oracle checks
both entire packet and RGB. Same own 8×8 two painter orders, image
3×2 scaled nonuniformly to5×4 full rect and clipped, mixed solid/particle.

The host validates fixed packet280 and RGB192 extent/hash, exact
record/table, signed full destination extent, clip/source dimensions
before GPU. Nonimage records compact first32 into existing public
ParticleInstances.metal instanced shader ABI; no CPU vertices or CPU
raster fallback in GPU host. Image compute reads existing RGBA8Unorm
and RGBA8Uint source, exact Q8 center formula with integer clamp and
full destination offset/size (no hardware sampler). Exact source texel
branch alpha0 skip/255 replace/partial floor; interpolated taps use
premultiplied Q8 weights and same rounded channel formula as original CPU.
With source≤64 and full dest≤4096 center numerator ≤(8191×64×128)+2048
and premult sum≤16711680; combined rounded channel numerator
≤16711680×255+8355840=4269834240<2^32. All operations nonnegative
except center subtraction (explicit signed clamp). Separate tracked
ping-pong target per image computes entire tiny8×8, ordered render
Load/Store continues on current target, no in-place image hazard.
Unavailable shader/pipeline/texture/fence fails closed.

## Actual

Official Wang1.0.11 Mac ARM64 strict ownership995 functions/35 modules,
zero diagnostics. Direct emitter/independent oracle/SDK compile exit0.
Apple M4 actual offscreen: all256 RGBA8 byte values exact round-trip
through scaled compute with no-image bounds/readback, pad unchanged and
terminal completion. Both mixed orders complete RGB192 exact, no
mismatch/max channel delta0, all 64 alpha bytes255 and row padding zero,
terminal command completion. Two instanced nonimage records and one
scaled image compute pass in three ordered runs. Independent fixture
contains four exact texel, twelve interpolated and two zero-alpha image
visits (counts overlap); direct producer zero CPU vertices/batches,
separate ordinary CPU reference12.

| Order | Hit | Complete RGB SHA-256 |
|---|---:|---|
| image-top | 1 | af189fedc64d13c352822acd3db60d3440ae5cb14f21b0bab57cd671bc3a8359 |
| back-top | 0 | 689b2dbadaf45a02ea47cd182aef610811a0e133dde9055bdb361dc3445acfc2 |

Three same-size tampered inputs (particle shader, scaled image shader,
CPT2 payload) SHA refuse exit2 before device, no device stdout. Genuine
run exit0, terminal fixtures2 exact. See ActualReceipt.json for exact
compiler/source/fixture/raw receipt and actual stdout.

## Reproduce (developer only)

```sh
python3 experiments/CanvasPixelPreview/ScaledTextureMetal/VerifyCanvasScaledTextureMetal.py \
  --repo-root . --wang /absolute/path/to/official/wang \
  --output /absolute/path/to/new-owned-scratch --run-own-metal
```

Apple ARM64, exact official Wang, Python and developer SDK only.
Exact pinned readset checked before exclusive owned output directory;
bounded processes and no runtime C dependency or provider changes.
Whole-target tiny image ping-pong is explicitly not a performance
strategy. No generalized GPU texture scaling/filtering, default
renderer, throughput/FPS, allocation, deployment, display/window,
capture, physical or user data claim. Prior linked WBC held, not rerun.
