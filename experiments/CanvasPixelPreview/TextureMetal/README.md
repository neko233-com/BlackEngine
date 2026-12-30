# Own synthetic CPT1 exact image-floor Metal proof

Developer-only, not imported by the engine. Wang1.0.11 (CWANG=0),
BlackEngine >=0.5.0. Exact public CPT1 source
`7341de1fc4e9a90c0d1946b0918116e13844f1d5`. A real bounded textured
Canvas emits its detached CPT1 directly; separate ordinary CPU Canvas
renders the reference, and independent Python integer oracle compares
all packet and RGB bytes. Two painter orders, three records/runs (one
solid, one particle, one cropped RGBA8 image).

The developer host validates exact shader and CPT1/RGB extent/hash and
record/table/clip structure before Metal device creation. It compacts
non-image record first32 bytes to the existing exact public
ParticleInstances.metal ABI and uses existing instanced alpha render
(one vertex-id generated quad per record). Image pass is a separate
integer compute kernel reading previous RGBA8Unorm and exact RGBA8Uint
source texels, then writing a different texture (tracked ping-pong).
Byte round-trip tested; alpha0 preserves existing pixel, alpha255
replaces, partial floor `(src*a+dst*(255-a))/255` exact, not standard
floating nearest blend. Each tiny image pass copies the entire 8×8
destination; ordered subsequent render Load/Store continues on the
current target. No CPU raster fallback or in-place read/write hazard.
Actual terminal command completion and aligned blit checked.

## Actual

Official Wang1.0.11 Mac ARM64 strict ownership984 functions/35 modules,
zero diagnostics. Driver/independent oracle/developer SDK compile exit0.
Apple M4 actual own offscreen Metal: all256 distinct RGBA8 byte values
round-trip across one8×8 compute pass/readback, padding unchanged and
terminal completion. Both mixed frames complete RGB192 bytes exactly,
all 64 destination alpha255, row padding unchanged zero, zero mismatch
and max channel delta0. Two instanced nonimage records and one image
compute pass in three ordered runs. Direct producer zero CPU verts/
batches; separate ordinary CPU reference still builds12 vertices.

| Order | Hit | Complete RGB SHA-256 |
|---|---:|---|
| image-top | 1 | 2598cf83bfe48f912aeeab71800796db19b73d839738a237f33d4868f2e43ded |
| back-top | 0 | 689b2dbadaf45a02ea47cd182aef610811a0e133dde9055bdb361dc3445acfc2 |

Three same-size altered inputs (existing particle shader, image-floor
shader, CPT1 payload) each SHA refuse exit2 with no device stdout.
The genuine run exits0, terminal two fixtures exact. Initial verifier
receipt newline parser refusal occurred before any effects; only
the escaped newline syntax corrected, source/shader/fixture unchanged.
See ActualReceipt.json for exact pins, raw receipt SHA, actual stdout
and initial parser-only custody.

## Reproduce (developer only)

```sh
python3 experiments/CanvasPixelPreview/TextureMetal/VerifyCanvasTextureMetal.py \
  --repo-root . --wang /absolute/path/to/official/wang \
  --output /absolute/path/to/new-owned-scratch --run-own-metal
```

Requires Apple ARM64, exact official Wang binary, Python and developer
Metal SDK only for this isolated proof. Exact source bytes checked
prior to exclusive owned directory and all processes bounded; unavailable
capability refuses, no software fallback. No user C compiler/runtime
dependency, visible display/window/capture/user data, default provider,
general GPU textures/scaling/glyphs/renderer, allocation/throughput/FPS
or production deployment claim. Full tiny target ping-pong copy is
explicitly not a performance strategy. Prior linked WBC preparation
remains held, not rerun.
