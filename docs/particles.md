# Particle system (CPU side)

Wang 1.0.11 / BlackEngine >=0.5.0. Pure CPU interaction/simulation: fixed SoA
slots, reusable typed spawn appearance, deterministic emission. This source
checkpoint does not qualify GPU drawing, Canvas compositing or visible output.

## API and ownership

| API | Contract |
| --- | --- |
| `ParticlePool.PoolNew(capacity)` | 0..131072 logical slots; 0 remains the valid empty sentinel; rejected capacity returns an empty non-ready pool. |
| `ParticlePool.StyleNew(size0,size1,r0,g0,b0,a0,r1,g1,b1,a1)` | reusable appearance, nonnegative sizes ≤1e9 and RGBA channels 0..255; create outside emission loops. |
| `ParticlePool.PoolSpawn(pool,x,y,z,vx,vy,vz,life,lifeMax,style)` | 10 arguments, existing slot or -1; invalid style/motion/lifetime or full pool refuses before touching slot state. |
| `Emission.EmitterNew(x,y,z,rate,speed,spread,dirX,dirY,dirZ,lifeMin,lifeMax,style,seed)` | 13 arguments; copies style once at construction; seed in 0..2^31-1, spread 0..1, axis components within -1..1; finite bounded scalars. |
| `Emission.EmitterUpdate(e,p,dt)` / `EmitterBurst(e,p,count)` | detached `EmissionReceipt`: `Ok`, `Attempted`, `Spawned`, `Dropped`; 0..131072 attempts per call, dt 0..3600s; invalid input returns an empty refusal before phase, RNG, or pool changes. |
| `Simulation.SimStep(p,cfg,dt)` | existing in-place forces, collision and curves; invalid pool/config/dt returns -1 before stepping. |

Each admitted attempt consumes exactly four LCG draws (lifetime and XYZ),
including attempts dropped by a full pool; the same admitted input sequence
keeps deterministic RNG progression. Fractional phase survives admitted
updates, and refusals preserve it. No new object per particle, no SoA list
growth after initialization; one detached receipt object per emission call.
This is not zero total allocation per frame or allocator/RSS qualification.
No hostile mutation guarantee for the existing public SoA columns; numerical
long-running simulation overflow is not part of this bounded admission proof.

Style and emission are intentionally typed, not a compatibility wrapper for
the former 19-/22-argument signatures. Mechanical changes cover the existing
CanvasEmitter/CanvasGlCheck/CanvasGl/CanvasParticles and historical benchmark
callers. CanvasEmitter and CanvasGlCheck create their reused styles outside
loops. No renderer or CanvasSystem behavior change is included.

## Storage and behavior

There are 19 float64 attributes (position3, velocity3, lifetime2, age1, size2,
RGBA8) plus the alive marker. That is 160 logical B/slot, plus the separate
8-byte free-stack entry = 168 B per logical slot (not allocator/boxing/RSS).
At 100000 logical slots this is 16,800,000 B (~16.02 MiB) before overhead.
The previous 100k benchmark source is retained with only the typed API call
migration. Its historical results are not a current Wang1.0.11 qualification;
it was deliberately not run here.

Gravity, drag, point attraction, ground restitution, normalized lifetime and
size/RGBA interpolation retain the earlier CPU semantics. The free stack
reuses slots without replacing their attribute lists.

## Actual direct qualification

Official Wang 1.0.11 Mac ARM64 compiler SHA-256
`da1e03b7ec26f5a51114ba8cb23aaad987791f16a361fcdc2c4cd2a0422f9f9b`,
`CWANG=0`, private empty PATH/home/sandbox. Strict ownership 44 functions /
4 modules for new admission fixture, 46 / 4 for original leaf. Actual 3
new + 5 original direct tests each Source VM, WBC, native = 24 passing
executions, 0 failed/skipped/unsupported. Original 1000-frame pool-length
fixture, same-seed, overflow reuse, ground bounce and curve/death preserve
assertion behavior. The original sixth FlockSubmitsToASingleBatch is unchanged
in `tests/ParticlesRender.test.wang` with its required setup; it remains
unqualified because of the separate linked render graph. No existing test
case removed or duplicated.

Independent integer recurrence for seed99 after 12 draws (3 attempts incl
one drop) = 1433954231; after a freed-slot fourth attempt (16 draws) =
1327614035. Its lifetime = 1.5188020635396242 and velocity =
(-17.752339404076338, 9.187959976494314, 8.511729162186384). The test checks these
against the actual slot and validates detached prior receipt, copied style,
wrong capacity/work, negative/NaN values and no state mutation on refusal.
Original pre-correction Source run had 2/3 pass and E_TRAP_NAN_ORDER; corrected
self-equality guards precede all ordered admission comparisons and the
unchanged negative case plus public bounds negatives pass in all modes.

Exact raw corrected receipt SHA-256 `8407423faddadfa876532e1dd861875033ccbf3bfeb56aaea6cde2938a9f557b`; retained initial failing
Source JSON SHA-256 `38d113cbd2c7c0e3b3afa67fa20f5fd2737363187775f58927732aeaad95a4ee`.

Renderer, CanvasSystem linked tests, 100k benchmark, real UI/GPU device
instancing, draw call, performance and allocation measurement remain separate
qualification. No screen or GPU claim.

## CanvasEmitter direct compatibility (canonical 1.0.11 source)

Existing absolute-time CPU emitter, not a second simulator: style is reused
outside the existing creation loop; existing visual sample revision semantics,
seeded positions, integer rounding, staggered phases, rewind, fade and
zero-capacity refusal sentinel unchanged. Official semantic import rename
plans applied exactly six occurrences in CanvasEmitter (pool→ParticlePool) and
28 in private direct fixture (fx→CanvasEmitter), no source body edits beyond
the earlier typed call migration. Private explicit local manifest used for
compiler preview/apply; initial `E_REFACTOR_INPUT` without that manifest was
retained, no source changes on that refusal.

Actual official 1.0.11 Mac ARM64 strict31 functions/3 modules zero diagnostics;
five original direct cases every Source VM/WBC/native mode (15/15, zero
failed/skipped/unsupported). Public `tests/CanvasEmitter.test.wang` is exactly
the derived direct source. Original sixth `CanvasSystemClipsLocalMotionAndReproducesTheSameFrameHash`
preserved with its original linked imports in `tests/CanvasEmitterRender.test.wang`;
case is not qualified in this direct cohort. No test case removed/duplicated.
No CanvasSystem, hit-test, render, GPU or physical display claim.

Corrected actual raw receipt SHA-256 `8ee924d76253762c22413dac87ef50ff49c62e9096c3f34c29ce93f1c92c9d67`.
