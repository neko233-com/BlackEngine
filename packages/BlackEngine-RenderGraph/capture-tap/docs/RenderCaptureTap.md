# Owned game render target capture tap (pure control)

`AddCaptureCopy` adds an actual side-effect pass in a candidate existing
RenderGraph, reading exactly one named resource and writing none. This
retains the resource version until the pass's copy enqueue. Selecting
"clean scene" vs "HUD/composite" is an application choice of distinct
immutable graph resource names; a resource slot may alias a later
version but the exact selected pass/port must still name the original.
The capture operation does not invent UI semantics from a name.
`Resolve` requires a compiled internal RGBA8/sRGB8A8 target, exact
owner/source generation, selected pass, resource, actual physical
slot, dimensions and aligned row stride. `Open` re-resolves against
the actual supplied plan before admitting a supplied descriptor.
Invalid candidate graph cannot replace a prior working pipeline.

This is **descriptor-only mock authority**, not a platform permission
or real native capture token. The application serializes access and
must advance source generation on plan/target changes. The real
renderer must independently validate its target identity, render
pass/queue and ownership; copy into a separate capture-owned staging
buffer before resource reuse, retain source resources through the
actual copy dependency/fence, and only publish actual completed
fences. Plan Execute releases physical slots after enqueue; copied
staging must remain alive independently. No OS display/window capture,
desktop enumeration, microphone, speaker, file or network actions.
No synchronous glReadPixels fallback.

The session reserves 2–8 descriptor slots with checked aggregate
staging budget ≤256 MiB and per-frame bytes ≤128 MiB. It uses fixed
scalar free/order rings, amortized O(1) terminal retirement and no
pixel allocations or copies in Wang. Each admitted frame returns one
small metadata descriptor; the future provider owns actual GPU
staging buffers. Input is relative monotonic signed nonnegative
`CaptureUs` (common engine/session microsecond epoch). Cadence uses
exact rational fps (≤240) and quotient arithmetic; `PtsUs` and
`DurationUs` are floor-boundary differences relative session start,
not inferred wall time. Skipped cadence and dropped newest under
backpressure are distinct; no render stall or reusing in-flight
storage, and no claim of lossless capture.

Reservation identity binds owner, source/session generation, actual
selected graph descriptor, unique ticket and logical frame sequence.
Submitted requires positive monotone provider fence serial. Terminal
accepts only exact pending ticket and matching fence with exact
payload length on success or zero on failure. Out-of-order terminal
receipts are retained; Acquire only leases the earliest successful
frame after all prior rows terminal, preserving timeline order;
failed/aborted head rows retire. Leased slots free only after exact
Release. Stop prevents new reservations/submissions, already submitted
work remains until terminal, held leases remain until release; close
refuses until drained. A still-reserved, not submitted row can be
aborted; no fake cancellation or freeing pending GPU commands.
This initial pure model does not claim actual GPU copy, codec,
recorded file, live distribution, performance or capture permissions.

## Controlled actual pure graph witness

Exact RenderGraph source SHA256 `82cceb6955779a3e231c6cfe90d72bf5f0767850d9f682e4288e600067ea500d` is byte-identical at immutable rendergraph-v0.1.0 (bbf0a044...) and development main 6c327bbe. Exact official Wang 1.0.11 Mac ARM64 CWANG0 compiler SHA256 `da1e03b7ec26f5a51114ba8cb23aaad987791f16a361fcdc2c4cd2a0422f9f9b`. Actual strict ownership zero (73 functions, 3 modules), 3 exact synthetic cases independently in source VM, WBC and native, no unsupported. Tests execute real compiled Graph against resource-version mock renderer, exact fractional cadence and ordered fences/leases/drop/stale/stop/large clock. No GPU pixel readback or OS capture. Raw stdout SHA256:
- strict: `149fb89d61f80e4204ef673c09508dc92964993d83d61a87a10ac6e6b490bb7a`
- vm: `f0a8608ac2a93174c90ad777168c591bea4a293be858cd23ab23045c53e56769`
- wbc: `dcedbd19a728de3a442fe412990a91db34bdc0d47b2a6af5e9298b527cd51571`
- native: `47b6ec4ebea58bfe9ed76684560bcc569d66e2941a2b3cdf32223f42cc3113f2`
