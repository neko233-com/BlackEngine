# Realtime GI: bounded CPU reference transport

The pure Wang module `src/render/RealtimeGiTransport.wang` is an independent
Lumen-like diffuse transport reference over the engine's existing
`RealtimeGi.Volume`. It is not an implementation of Unreal Lumen or a replacement
for the renderer. This does not requalify the historical OpenGL/Metal host code.

Create with an explicit maximum cell budget (at most 32,768); solve with an
explicit ray-work budget (at most 16,777,216). Each nonempty dimension is
3–256, rays are six cardinal directions with 1–64 steps, and the input volume's
bounce count is 1–4. A successful solve publishes one complete new revision.
An invalid atlas/material, excessive work, invalid direct-light parameters or
invalid sky is refused without changing the published revision. Sample returns packed Q8
linear RGB; use Red/Green/Blue to decode. SliceRgba8 makes a caller-owned,
bounded diagnostic slice with opaque alpha and clipped HDR (no tone mapper).
No frame allocation or physical scanout is claimed. Four preallocated scalar radiance fields provide a published generation,
two Jacobi scratch fields, and one direct-light scratch field. The opt-in
progressive path also owns a bounded exact source witness.

Opaque surfaces inject emissive energy and reflect the previous incident-side
air value (reflectance capped at 239/255); a wall cannot sample the field on its
far side. A ray only sees sky if it really exits the volume; exhaustion is dark.
Changed or removed emitters require a new solve; no temporal reuse or stale
history is part of this first scope.

## First transport phase: reproduction and historical qualification

With official Wang 1.0.11 (select the qualified target-specific package), from
the repository root:

```sh
wang check tests/RealtimeGiTransport.test.wang --ownership --json
wang test tests/RealtimeGiTransport.test.wang --strict -j1
wang test tests/RealtimeGiTransport.test.wang --strict --wbc -j1
wang test tests/RealtimeGiTransport.test.wang --strict --native -j1
python3 -I tests/fixtures/RealtimeGiTransportOracle.py
```

Python is an independent maintainer oracle only, not a runtime dependency.
Initial emissive/sky phase (before direct-light admission), actual Apple ARM64 scoped official CWANG=0: strict zero diagnostics (3 modules,
41 functions), Source VM/WBC/native each 3/3. The independent tuple-grid oracle
matched 140-byte RGBA slices after one and two bounces, red Q8 front 171 and 224,
behind-wall zero. Pixel SHA256:
- one bounce: `d9e10a522a32e8c30985237513adefbeba4e82a290056a7c6380d59fd1d3092b`
- two bounces: `806c7296232af4e0699c3f50a3d3690c7681c2db550574f11b4dfc070f62c1c5`

The initial tests covered moved/removed emitter, true sky exit vs exhausted ray,
invalid budget/material, and then-explicit direct-light refusal. The existing
volume source was unchanged (`ae1afccc7bf6aedfe8b508040d8b8d36e395c3e77bab76abe99a9d7e0d1dce66`).

Tiny native timing witness: `tests/RealtimeGiTransportBench.wang`, a synthetic
7×5×5 volume, two bounces, eight steps, 16 solves after one warmup. Actual
4,392µs total (274.5µs/solve) on one Apple ARM64 Mac, 16,800 maximum ray steps
per solve, matching the two-bounce digest. This is a microfixture, not FPS,
large-scene throughput, physical GPU, or real-time acceptance.

Raw log SHA256: strict `1556789e9ad3b31506f1b1fcfb1d7f29a89e7068894a4ab9a3d6659ab970bee3`;
Source `44e0de57ba251f7bb01bfa822a148067b77621398cc3ab03893ebdd53e1a57aa`;
WBC `c0ab57106e92a59013a18ac666928bea05c6ec5ae3724504125151c131ed9aef`;
native `47b6ec4ebea58bfe9ed76684560bcc569d66e2941a2b3cdf32223f42cc3113f2`;
oracle `7e547304d9d4f47932eaca1740f073f883d80e8f97624670a5816fabd003f6e9`;
benchmark `364342ba6b277d3a47be542c4ea702db7d8c40080a749f7ed27de31500fc324f`.

## Direct-light DDA phase

Point sources must have finite world coordinates in the existing volume,
linear RGB energy in [0,4095] and an air endpoint. Position/radius are snapped
down to Q8 grid units; radius is 1/256 to 256 cells. Outside and solid
endpoints intentionally refuse, rather than silently clipping or injecting
through geometry. Distance falloff is linear in the squared-radius remainder
and is zero at or outside radius. Shadowed sun requires a finite normalized
direction (snapped to signed Q8), then an actual traversal escape. Unshadowed
sun explicitly adds its color without a visibility traversal. No geometry
visibility is claimed for unshadowed sun.

Each grid-boundary crossing compares exact integer fractions by cross
products. Equal crossings inspect every nonempty subset of the crossed
neighbors before advancing: a corner-touching occupied voxel blocks the ray.
A point endpoint exactly on intersecting planes checks the touched neighbors
before accepting arrival; exhaustion is dark. The direct-light field
contributes to each air probe and subsequent Jacobi incident-side reflection,
not an additional repeated direct term per bounce. It is private scratch;
invalid solve input cannot replace the old published field.

Conservative work receipt adds per-cell 7×steps for each point source,
7×steps for shadowed sun, or 1 for unshadowed sun, to the previous
6×steps×bounces per-cell bound; all still respect the caller and global cap.

Actual official Wang 1.0.11 Apple ARM64 stock0: strict zero diagnostics,
58 functions / 3 modules; Source VM/WBC/native each 7/7, no unsupported.
The previous two no-direct pixel goldens remain exact. Independent Python
maintainer oracle (rational plane intersections rather than the implementation's
integer DDA): `python3 -I tests/fixtures/RealtimeGiDirectOracle.py`.
Three independent direct-light 60-byte RGBA slice SHA256:

- point-open: `6169a77e81e486180488c4aa7f5b2c57d839f4fd79a8943b9f83b77d6ae969aa`
- point-blocked: `11d8fcf51603fde9c6879cd9ee2eb32194b2f843d70b94bb242655d6dee3e362`
- sun-blocked: `606b0e365b02c78d5be898789b34f6db26ac4ced79815fe9347fb0ed63d98719`

Actual tests include diagonal supercover corner occlusion, finite point
attenuation and movement/removal, exact intersecting-plane endpoint, true
sun escape versus exhausted budget, explicit unshadowed path, invalid
light endpoint/radius/direction/color and work-budget transactional refusal.
Raw log SHA256: strict `db0939d8ee2da16dd13eff38016b8c0190feeb7b5325ac6d55e9147644fab004`;
Source `a98d3ccf62f02133b756ec8ab851b0f7ae23bee46f36903f69d39e67ec17943f`;
WBC `45b395ca57dc97994de10b47b189f57974c5bd49f05e0f71ea17c9eb8d462081`;
native `8ce6ceb2ea7f677a75a65df80c893af4046c6feca009fbc05e38212b4bbdb4d7`;
oracle `67ae9a4769fdb01defea075baffb27e1e44509b94b4e74e237b2b67cd99370a4`.

## Progressive exact-source probe updates

Use the opt-in `Transport.Advance(v,steps,maxWork)` for one Jacobi pass per
call. A completed, unchanged input returns a reuse receipt, the same published
revision and zero new ray work. This still validates the source and compares
its exact scalar/cell witness, O(cells + point count); it is not a zero-cost
or dirty-region incremental scene check. The fixed transport owns a
preallocated cell witness, 14 environment/configuration floats and up to
16×7 point-source floats. It does not retain the input Volume or a raw handle.
Inactive sun direction is irrelevant and canonicalized; all active source
fields and all occupancy are compared directly (no hash collision or reliance
on staticRevision). The input must not be concurrently mutated during this
synchronous call.

A changed scene, light, steps or bounce target restarts at pass1 with no
previous irradiance from the old source. Moving geometry, emitter removal
or disocclusion cannot reintroduce stale prior energy. On an exact subsequent
call the same source's previous complete pass contributes incident-side
reflection. The direct field is rebuilt only on a new input generation; it
contributes the same direct energy once at each pass. The receipt identifies
pass/target, reuse, invalidation, published revision and conservative ray work.
Every new pass needs 6×steps×cells; a changed input additionally budgets
the direct ray work from the preceding section. Invalid input or insufficient
work refuses without changing the previous published field or exact witness.
A successful full `Solve` remains independent and clears the progressive
witness, so a later Advance starts a new progressive generation.

Actual official Wang 1.0.11 Apple ARM64 stock0: strict0 (68 functions,
3 modules), Source VM/WBC/native 10/10 each. The seven preceding exact
direct/emissive/sky controls remain green; the three new tests compare
all 175 cells for each progressive pass1–4 to a separately recomputed
full Solve, verify completed reuse at minimal caller budget with no ray work,
dynamic corner wall and disocclusion plus point-light movement/removal
at unchanged staticRevision, and failed source/budget retention followed by
resuming the exact prior witness. This is progressive deterministic
probe refinement, **not** camera history blending or large-scene performance.

Raw log SHA256: strict `99b208d71feffdf89d19b59195cc3a43755dfc6d83d4bc7abec591037dedbdb8`;
Source `fc807ad4cc84af5fc690a2c3c040feebd07a7568efddb9f4da310a8d75a4316a`;
WBC `90aa6730a4ac7d505d29cdba54d9b60fb55ca9ef1454b41827783eef99940a7e`;
native `b023aaf8b55c48868b2b1dfd062e7aceb33dfc224de553e6aa04cb23ce801ea2`.

## Checked typed Scene/material stage

The existing `RealtimeGiScene` now also exposes `PrepareChecked(stage,scene,
maxTriangles,maxSamples)` for the pure reference. It uses the actual
engine Scene/Entity/Mesh/Material/TRS and existing Volume.Triangle,
not a second scene or raw mesh-pointer representation. The caller owns an
independent preallocated stage Volume; an active generation can be kept
separate. This synchronous entry retains no borrowed scene or stage in its
scalar receipt. A successful stage can be passed directly to Transport.Advance
or Solve. No concurrent mutation of input/stage is allowed.

Complete preflight before Clear/Environment/Entity: exact canonical stage
atlas and original/current list sizes, empty dynamic-touched state, bounded
revision headroom, max32,768 cells, 1024 scene entities, 8192 triangles,
65,536 stored vertices per mesh and 16,777,216 conservative triangle sample
operations. The explicit caller triangle and sample budgets must also pass.
Visible alpha must be valid; nonopaque or hidden geometry is explicitly
excluded. Opaque material colors, light/ambient range, transform/input
indices and all referenced transformed vertices are checked. Any geometry
outside the selected half-open stage refuses instead of silently clipping.
The existing voxel triangle subdivision is bounded by (n+1)(n+2)/2
where n=ceil(2×grid extent), including degenerate input conservatively.
Validated geometry and scene environment are then staged via the existing
bridge functions, with no separate raw host or GPU fallback.

Actual official Wang 1.0.11 Apple ARM64 stock0: strict0 (504 functions,
17 modules), Source/WBC/native 5/5 each. The two original scene tests were
preserved with canonical aliases; three new tests exercise actual
Engine Scene cube/material/lighting, 12 triangles with exact conservative
180 samples, repeated equivalent rebuilt source continuing progressive
probe passes despite staticRevision changes, moved/hidden geometry clearing
old irradiance, invalid later index and stage/alpha/environment/outside/work
transactional refusals, and independent active/scratch volumes preserving
active geometry and irradiance on failure. A subsequent valid scratch
update publishes a complete new generation; old active geometry remains.
Existing historical OpenGL direct renderer is not requalified.

Raw log SHA256: strict `b5d887ee8fb5753abc34c5dbddb09e4dddaad0b5da13c7f8e738cc85f6bf903d`;
Source `a39287540bd14dd2cd1b84a7666dff6d9e3a7a94a34086e2d77c5a6a470b00fd`;
WBC `d1a4f588a1f7ca3a9ceb8c7bfce4af4f4cb6939869869f2345930dbdcea72f54`;
native `f9eb3143dd30ad22dc8f8fbc9d4048541a88d257e4a73dd5868e53f916d3d5fd`.

Next: dirty-region/version manifests for larger scenes, bounded GPU field
wire and typed compute/fence/readback provider, actual GPU parity.
No stock typed GPU compute exists in Wang 1.0.11; prior raw host shader
paths are not substitutes. No physical renderer, temporal image blur,
outside-volume light or updated FPS claim.
