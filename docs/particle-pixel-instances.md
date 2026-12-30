# Opt-in pixel particle instances (BPI1)

Wang 1.0.11 / BlackEngine >=0.5.0. This is a pure owner-local engine data
producer for an explicitly supplied consecutive particle painter cohort,
not a new Wang builtin, GPU provider, or default CanvasSystem renderer.

## Scope and ownership

`ParticlePool.Pool` remains the CPU interaction/simulation authority.
`PixelInstances.NewPixelInstanceBuilder(maxInstances,maxScans)` preallocates
two buffers of 32 + 32×maxInstances bytes (each up to 4,194,336 bytes,
8,388,672 total scalar payload bytes, not measured RSS). Logical instance
capacity 0..131072, accepted slot scan budget 0..524288. Invalid builder
limits refuse without sized allocation; zero capacity/zero work allows an
empty packet. No per-particle object or per-vertex object is constructed.

- `Begin(width,height,generation)` admits target dimensions 1..4096 and a
  positive owner-local generation greater than the last published version.
  Pending transaction must be finished or aborted first; unpublished
  generation may be retried. No source/layout generation authority is inferred.
- `Append(pool,sourceId,originX,originY,clipX0,clipY0,clipX1,clipY1,additive)`
  accepts an explicit integer origin and nonempty integer half-open clip
  inside the target. It validates live pool shape and all admitted slot
  scalars, counts exact active slots, samples existing CPU curves, applies
  existing RGBA channel truncation/clamp and square clipping. Visible
  resulting rectangle endpoints must be exactly integer pixel coordinates;
  fractional coverage is refused, not rounded or approximated. Invisible
  zero-alpha/zero-size/off-clip slots emit no instance.
- Scans full logical capacity (O(capacity) per append), writes only the
  hidden staging suffix in ascending original alive-slot order, appends in
  caller painter order, never reorders across blend modes. Counts/runs/scans
  update only after valid complete append. Late invalid record, capacity,
  corrupt source or budget refusal leaves the admitted prefix and previous
  publication unchanged. Each append is separately bounded; counters charge
  successful accepted scans, not unlimited caller retries.
- Consecutive same-blend records share a run. Caller must supply a
  consecutive particle painter cohort; do not combine across intervening
  opaque UI/glyph/sprites or arbitrary Canvas elements. No automatic Canvas
  layout, texture, clipping, sample-revision trust or cache reuse.
- `Finish` writes exact header and copies only used prefix once into
  separate active storage. `Snapshot` makes a detached used-prefix byte
  copy; caller mutation cannot change active packet. `Abort` discards
  staging authority and keeps previous active packet. No thread-safe
  concurrent mutation contract; synchronous owner calls only.

## BPI1 little-endian scoped record format

32-byte header: ASCII BPI1, width/height/count/run count/stride u32 at
4/8/12/16/20, positive generation i64 at24; stride=32. Exact total
32 + 32×count. Each 32-byte record: integer x0,y0,x1,y1 i32 at0,4,8,12;
RGBA8 at16..19; original pool slot u32 at20; caller sourceId u32 at24;
additive flag u32 at28 (0 alpha / 1 additive). Rect is fully clipped
half-open [x0,x1)×[y0,y1); stable source and slot data for diagnostic
correspondence, not authenticated native handles or a global owner token.

## Actual pure qualification

Official Wang1.0.11 Mac ARM64 SHA256
`da1e03b7ec26f5a51114ba8cb23aaad987791f16a361fcdc2c4cd2a0422f9f9b`,
CWANG=0, private empty PATH/home/sandbox, strict99 functions/5 modules zero,
3 exact cases each Source VM/WBC/native = 9/9 passing, zero failed/skipped/
unsupported. Complete wire byte assertions plus rollback after previously
staged record, exact scan/capacity, corrupt active count/state, wrong
generation, invalid NaN/fractional input, detached mutation, empty builder.

Independent tiny hand-authored clipped rectangle/packing reference
`scripts/ParticlePixelReference.py` also computes integer RGB blend
expectations for later GPU qualification; these are CPU oracle expectations,
not GPU actual. 8×6 target:

| Cohort | Count/runs | BPI1 SHA-256 | independent RGB144 SHA-256 |
| --- | --- | --- | --- |
| A B A | 8/3 | c080e1d03274a2254ab2e65696d0b8e11f4ad75172efb6a1b2b1c1d4f45e6b4f | dbb0c26bf9f040dcd0f136bb6df21cea3afdbecb8d5d81631094eb40a61686ac |
| B A | 5/2 | aa81892365a7a17da5a3ccde1f28e764451bccd9ec0dbe4d9f861c0fcab7fd8e | 8d060eb993c9fb5181ce75e77955930c8ab65240bb8df896f27b92d933624e6e |
| A B (same five records) | 5/2 | 072a2523e95d4dd360ee28db6be1526e7309c3bbddeb440e44ffc08eb3f8dd1e | 6de0b3fc4cf360ff9107533ecce2b75058653bf146912442de9654a4ddd7c80e |
| Empty independent builder | 0/0 | db363b40af7f78ae0e75ebd11fc9ceb629923e5dfb2abc685ffe9b1231a8a42b | 6e0470288b1d60521bef400d7bfe5e6a70e6f94b476b47bb3abb673d996bad29 |

Actual raw receipt SHA256 `657381d83c4cc41bedc4c8a09a8868b5b498e44a04bedf7528f9133c7763ddb5`.
The same-five reversed order changes independent RGB; no GPU dispatch,
hardware blending equality, texture atlas, Canvas compositing, visible UI,
FPS, throughput, actual high-cap memory or allocator claim from this test.
