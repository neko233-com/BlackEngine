# Existing Scene geometry to bounded GI tiles

RealtimeGiSceneTile.Builder uses one privately owned 8³ local Volume
and one 2 KiB material staging buffer, reusing the existing
RealtimeGiScene.PrepareChecked and Volume.Triangle (no duplicate
voxelizer). Absolute logical tile coordinates remain signed64
cache keys; floating point positions and transforms belong to the
supplied tile-local scene only. The application must partition
geometry into tiles: the existing exact source admission requires
all participating opaque visible triangle vertices inside [0,8)³.
Geometry crossing that local bound explicitly refuses; clipping
and full-world spatial indexing are future work, not silently supplied.

Entering and dirty operations first check owner-private cache
generation/token and exact active or entering absolute tile
coordinate. Stale/non-entering/duplicate requests fail before the
existing voxelizer. Supplied visual light/ambient are refused:
geometry material and explicit cache light snapshot are separate
inputs, and the first cache profile must not discard an active Scene
environment silently. After existing bounded mesh/index/material/
transform/triangle/sample preflight and local voxelization, the
builder writes the owned material scratch in canonical LE32 order.
The cache validates all material words and transfers only the exact
tile. Dirty replacement equality is a no-op, camera overlap retained.
Malformed scene/budget/environment or stale authority leaves active
cache/packet untouched. A camera or changed dirty tile invalidates
the old light snapshot until explicitly resealed. No scene or mesh
reference escapes the synchronous call. The caller must not edit
the scene concurrently.

This is an initial local tile producer, not a general crossing-triangle
clipper, complete large-world scene graph, cross-level renderer,
real-time frame budget, or GPU path. Actual typed GPU provider is
a separate compiler-owned boundary under qualification.

## Controlled actual Wang 1.0.11 Mac ARM64

Exact official compiler SHA256 `da1e03b7ec26f5a51114ba8cb23aaad987791f16a361fcdc2c4cd2a0422f9f9b`. Strict ownership diagnostics empty; 1 exact cases pass independently in source VM, WBC and stock0 native (no unsupported). Raw stdout SHA256:
- strict: `c9eb6f995cad5e6e00d490fdc4bd3b6274b365b3765e174bc7352ecd1d894f23`
- vm: `5a811261f177c0ad993a7f2c1e64a06a2519ffe9a3fe3aefc98e5e2b0b613522`
- wbc: `d4c9038b67c3def742fce54eaba719ed2c888a2f423021bba613b0f1246ad15e`
- native: `2ad86ff09559b1a117edae413d2189f6a7eee0a9364475f5e491837bf848ea04`
