# Realtime GI one-level toroidal material cache

The existing signed clipmap plan now has a first bounded, private payload
owner. This is a **single-level** exact reference, not a multi-level Lumen
renderer. The current material profile is the same packed little-endian
32-bit texel consumed by the existing transport and BGI1 wire. Each tile
is 8×8×8 cells, exactly 2,048 bytes. At side 2–4, storage is bounded to
8–64 tiles and 4,096–32,768 cells. The active and staging byte arrays
are allocated once (each at most 128 KiB); no tile objects or payload
aliases are retained. Construction requires enough staging capacity for
the initial full cube; a smaller per-update budget can subsequently be
supplied.

`Begin` admits exact expected owner revision, bounded entering count
and the actual signed64 camera against the existing Clipmap.Tracker.
An unchanged camera returns token zero, unchanged revision and does
not scan tile storage. Changed camera stages only disjoint entering
absolute tiles, one exact 2 KiB payload per toroidal slot. Validated
payloads are copied into fixed scratch; duplicate, retained, foreign
token, malformed extent/material and incomplete commit all refuse.
Abort drops only the stage. Commit publishes the recomputed exact
camera plan, copies only marked entering slots and retains the
overlap bytes. The loop is over at most 64 preallocated scalar marks;
no claim of arbitrary-size O(1) changes. Dirty resident tiles use
`ReplaceTile` with exact expected revision; equality is a no-op, invalid
payload leaves active data unchanged. All mutations are synchronous
with an exclusively application-owned cache, no cross-thread claim.

Camera/material change invalidates the light snapshot and packet
authority. `ReplaceLights` validates up to16 exact points (absolute
signed tile key + 0..2047 local Q8 coordinates, radius1..65536 Q8,
bounded Q8 RGB) against current air; sky Q8 values are independently
bounded. Every point is copied as scalars, not retained from caller.
A stale/invalid update preserves previous authority; byte-equivalent
unchanged light update preserves revision. Directional sun and
cross-level lights are not admitted in this first cache profile; no
implicit approximation or reuse of stale light after geometry changes.

`PublishPacket` first checks current scene/light revision, step and
bounce limits, exact BGI1 work and encoded byte cap. A changed scene
or config builds one bounded local-coordinate Volume and calls the
existing Wire.EncodeRequest, producing canonical BGI1. This step
reconstructs the full bounded active cube and allocates temporary
Volume/packet buffers; it is **not** an incremental radiance solver.
Unchanged revision/config returns the held packet receipt without
scanning material cells, ray work, or packet allocation. `CopyPacket`
is an explicit detached copy with independent maximum byte cap.
No GPU dispatch, temporal filter, multi-level blending, full-scene
streaming or physical realtime performance is claimed.

## Controlled actual Wang 1.0.11 Mac ARM64

Exact official compiler SHA256 `da1e03b7ec26f5a51114ba8cb23aaad987791f16a361fcdc2c4cd2a0422f9f9b`. Strict ownership diagnostics empty; 2 exact cases pass independently in source VM, WBC and stock0 native (no unsupported). Raw stdout SHA256:
- strict: `9394554ce6d140944a772b076aba8d9e289abf77965d9474765b74159883b721`
- vm: `18c8c92e70ff71ca9f8782c04f25d2bd84a80be4617912f5158bdc7760095ce9`
- wbc: `4b6c5d57f4470aba6a42adcc60f6cad05ecc41ea3f3f0222878d1281b59b5161`
- native: `19c63bc2197e3321046fb428d41ce079e2d64a3faf788bc16ea5c81cfe2155ec`
