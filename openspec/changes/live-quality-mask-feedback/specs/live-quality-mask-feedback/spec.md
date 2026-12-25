## ADDED Requirements

### Requirement: Signed BE4 quality override channel

The publish and Web catalog stack SHALL accept a signed `BPQ1` header carrying a quality tier 0..3 and bounded integer overrides, and the player SHALL apply accepted overrides without altering gameplay state.

#### Scenario: Publish and parse BPQ1

- **WHEN** `tools/test-live-quality-channel.ps1` runs
- **THEN** a P-256 signed BE4 catalog with `BPQ1:10000:main:2:gi_probes=128,render_scale_percent=80` verifies, parses to `{tier:2, overrides:[["gi_probes",128],["render_scale_percent",80]]}` and rejects invalid tiers/overrides

### Requirement: Tile visibility masks feed back into cluster culling

The VG cull shader SHALL consume the previous frame's 8x8 tile occupancy mask and skip clusters with zero occupied tiles in their projected screen rect.

#### Scenario: Hardware WebGPU mask feedback

- **WHEN** a high/ultra formal package runs on `apple metal-3`
- **THEN** `vgMaskFeedback=1`, `visibilityBuffer=1`, and the mask-feedback cull shader compiles with zero errors

### Requirement: Arbitrary-depth live-scene cluster hierarchy

The Web player SHALL build multi-level clusters from decoded BEM3 VBO triangles and recover its cull camera from the scene VP matrix.

#### Scenario: Live cluster hierarchy

- **WHEN** `node --test web/live_clusters.test.mjs` runs and a high/ultra package renders
- **THEN** 2/2 tests pass and `vgLive=1`, `vgLevels=3`, `vgClusters=17`, `vgTriangles=96`, `state=playing`, console errors `[]`
