# Realtime GI: bounded CPU reference transport

The new pure Wang module `src/render/RealtimeGiTransport.wang` is an independent
Lumen-like diffuse transport reference over the engine's existing
`RealtimeGi.Volume`. It is not an implementation of Unreal Lumen or a replacement
for the renderer. This does not requalify the historical OpenGL/Metal host code.

Create with an explicit maximum cell budget (at most 32,768); solve with an
explicit ray-work budget (at most 16,777,216). Each nonempty dimension is
3–256, rays are six cardinal directions with 1–64 steps, and the input volume's
bounce count is 1–4. A successful solve publishes one complete new revision.
An invalid atlas/material, excessive work, active point/sun light or invalid sky
is refused without changing the published revision. Sample returns packed Q8
linear RGB; use Red/Green/Blue to decode. SliceRgba8 makes a caller-owned,
bounded diagnostic slice with opaque alpha and clipped HDR (no tone mapper).
No frame allocation or physical scanout is claimed. The three preallocated
scalar fields provide a published generation plus two Jacobi scratch fields.

Opaque surfaces inject emissive energy and reflect the previous incident-side
air value (reflectance capped at 239/255); a wall cannot sample the field on its
far side. A ray only sees sky if it really exits the volume; exhaustion is dark.
Changed or removed emitters require a new solve; no temporal reuse or stale
history is part of this first scope.

## Reproduction and qualification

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
Actual Apple ARM64 scoped official CWANG=0: strict zero diagnostics (3 modules,
41 functions), Source VM/WBC/native each 3/3. The independent tuple-grid oracle
matched 140-byte RGBA slices after one and two bounces, red Q8 front 171 and 224,
behind-wall zero. Pixel SHA256:
- one bounce: `d9e10a522a32e8c30985237513adefbeba4e82a290056a7c6380d59fd1d3092b`
- two bounces: `806c7296232af4e0699c3f50a3d3690c7681c2db550574f11b4dfc070f62c1c5`

Other tests cover moved/removed emitter, true sky exit vs exhausted ray,
invalid budget/material, and explicit active direct-light refusal. The existing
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

Next: deterministic bounded direct-light DDA with point/sun and scene/material
bridge; revision-aware probe/history updates; typed GPU parity on an actually
qualified provider. These are not included here.
