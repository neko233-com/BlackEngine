# Explicit particle lifetime easing policies

The existing SoA particles interpolate `SpawnStyle` start/end values using the stock normalized lifetime `t` in `[0,1]`. `PoolNew(requested)` and `ParticleEffectNew(settings)` remain all-linear by default; the original `ParticleEffectSettings` shape and defaults are unchanged. To select an authored policy, use `PoolNewWithCurves(requested,sizePolicy,rgbPolicy,alphaPolicy)` or `ParticleEffectNewWithCurves(settings,sizePolicy,rgbPolicy,alphaPolicy)` with named integer policy constants from `Pool.wang`:

| Policy | Progress |
|---|---|
| `LifetimeLinear` (0) | `t` |
| `LifetimeEaseIn` (1) | `t²` |
| `LifetimeEaseOut` (2) | `1 − (1 − t)²` |
| `LifetimeSmoothStep` (3) | `t²(3 − 2t)` |

Size, RGB (all three channels together) and alpha independently select immutable policy scalars on the pool. The factory checks all three policy values and capacity before any positive-capacity pool creation; invalid policy returns an inactive zero-capacity owner. `SizeCurvePolicy()`, `RgbCurvePolicy()`, `AlphaCurvePolicy()` report the copied policy. No additional pool list, key table or per-particle object is introduced. Three scalar fields extend the pool object layout, not its per-particle SoA lists. No heap/RSS or performance measurement is inferred. Existing effect settings stay detached and the caller controls lifetime and stock simulation as before.

The five existing `Sim.CurveSize/R/G/B/A` helpers transform only the existing normalized lifetime using one shared scalar `LifetimeProgress`; linear returns the original `t` unchanged followed by the original interpolation arithmetic. The other policies use bounded scalar binary64 arithmetic with the stock valid normalized lifetime. No new curve-key interpreter, multi-knot curve, asset schema, editor contract or texture sampling. Existing CPU Canvas `FeedParticles` and BPI admission already call the same stock curve helpers; their implementations, wire formats, painter/hit order, clipping and default paths are unchanged. The explicit bounded pixel cohorts still refuse unsupported fractional coverage instead of rounding or silently falling back. Use the existing non-pixel path for general fractional geometry; no GPU capability is added by this feature.

## Actual focused qualification

Official Wang 1.0.11 CWANG=0 Apple ARM64 strict ownership zero (pure134 functions/6 modules; linked1102/38). New pure3 + unchanged Particles5, ParticleAdmission3, BurstTimeline3, CircleImpulse2D3, ParticlePixelInstances3, ParticleEffect2 = 22 each Source/WBC/native (66 actual). New linked2 + unchanged PixelParticleEffect2, PixelTargetParticles2, PixelDirectPacket3 = 9 each Source/native (18 actual), total84 actual first attempt, no failed/skipped/unsupported. Exact raw receipt SHA256 `2846329ba6e8ea3007b22bdb35f4fd2da12d1a0b6a33e7ac6ed9606622dafd3d`. Historical linked WBC preparation held and not retried.

- Independent dyadic quarter, midpoint and three-quarter values for size ease-in, RGB ease-out and alpha smoothstep at the same lifetime: size4/16/36, RGB(70,35,14)/(120,60,24)/(150,75,30), alpha20/64/108 with exact endpoint controls. Default and explicit all-linear output exact original interpolation, position/slot/free/style unchanged. Explicit typed effect retains copied style/policies after caller edits, stock lifetime progression; invalid policy with a nominal maximum requested capacity refuses with empty arrays before real allocation.
- Own 12×8 synthetic target-pixel effect: alpha0 omits the particle; quarter rectangle is exact and midpoint/three-quarter are clipped by the existing parent. Independent enumerated records and integer RGB blend oracle match full CMP1 packet (72 or104 bytes), all288 RGB bytes and all96 target hit positions for each phase, plus outside control. Normal renderer retains its four vertices per visible quad; compact path zero on this tiny trace only. Stock pulse with t=1/8 produces size1 centered at integer coordinates, half-pixel edges correctly refuse in the explicit bounded pixel cohort without advancing frame/counters or changing prior detached packet; stock step to t=1/4 permits exact same-frame retry and full expected packet.

Functional CPU/compact proof only; no default deployment, renderer/provider or GPU/physical display claim, arbitrary multi-knot authoring, heap/RSS or FPS claim.
