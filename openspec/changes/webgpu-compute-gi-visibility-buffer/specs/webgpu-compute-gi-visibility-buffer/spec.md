## ADDED Requirements

### Requirement: Compute ray-traced GI probes shade high/ultra WebGPU players

The Web player SHALL bake deterministic compute ray-traced irradiance probes from baked scene triangles on high/ultra tiers and sample them during fragment shading without CPU readback.

#### Scenario: Hardware WebGPU GI readback

- **WHEN** `node web/verify-lumen-gi.mjs` runs on `apple metal-3`
- **THEN** 256 probes × 16 rays × 32 triangles produce 256 non-zero radiance values with non-uniform min/max, and `web/lumen_gi.test.mjs` passes 3/3

### Requirement: Cluster raster writes a visibility buffer and tile mask

The VirtualGeometry cull shader SHALL publish `firstInstance = slot`; the player SHALL rasterize visible clusters into `r32uint` + `depth32float`, build an 8x8 tile visibility mask, and resolve visible pixels over the base scene.

#### Scenario: Baked VG visibility buffer hardware readback

- **WHEN** `node web/verify-visibility-buffer.mjs` runs on `apple metal-3`
- **THEN** `clusters=3`, `triangles=10`, `occupiedTiles=13`, `nonBackgroundPixels=189`, and the formal `-VirtualGeometry -Quality ultra` package reports `state=playing`, `visibilityBuffer=1`, `vgVisible=3`, `giProbes=864`, `vsmResident=4` with zero console errors
