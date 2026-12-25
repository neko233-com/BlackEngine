## 1. Control layer

- [x] 1.1 Add `src/render/VirtualShadowMap.wang` with config/key validation, priority/dedupe planning, fixed physical slots, LRU eviction, rejection and cumulative statistics.
- [x] 1.2 Add `docs/virtual-shadow-map.md` and link quality-tier VSM fields.

## 2. Verification

- [x] 2.1 `tests/VirtualShadowMap.test.wang` 2/2 VM and 2/2 native on macOS Apple M4 (2026-12-25); strict ownership passes.
- [x] 2.2 Covered invalid config/requests/frame, 4-request/3-slot planning, hits, LRU eviction, full-slot rejection, dedupe, clear and cumulative stats.

- [x] 2.3 Add `web/virtual_shadow_map.mjs` + `web/virtual-shadow-map-smoke.html`: WebGPU depth32float atlas, two depth-only page render passes via viewport/scissor, page-table storage and textureLoad sampling pass. macOS M4 Chrome `apple metal-3` returns `ok=true`; pages 0/3 shadow pixels `[26,26,26,255]`, lit pixels `[204,204,204,255]`, unmapped pages 1/2 lit, errors `[]`.

- [x] 2.4 Add `web/virtual_shadow_map_3d.mjs` + `web/virtual-shadow-map-3d-smoke.html`: 3D directional-light two-level clipmap, depth32float page atlas, per-page viewProj, caster box invalidation, dirty-only redraw and receiver depth compare. `node --test web/virtual_shadow_map_3d.test.mjs` 2/2; macOS M4 Chrome `apple metal-3` hardware readback `ok=true`, initial 4 dirty / moved caster 2 dirty / static 0 dirty, old shadow `[31,31,31]` -> lit `[219]`, new shadow lit -> `[31]`, lit constant, errors `[]`.

## 3. Follow-ups

- [x] 3.1 Add `renderDepth`/`setCasterTriangles` to `web/virtual_shadow_map_3d.mjs`: scene VBO triangles become shadow casters with AABB region invalidation; `request(keys, frame)` dedupe + LRU eviction + dirty-only redraw.
- [x] 3.2 Wire 3D VSM into `web/player.mjs` + `web/player_vsm.wgsl` for `-Quality high|ultra` (`data-quality`): 4-page level-1 clipmap, page-table `textureLoad` shadow term with normal bias, cache-driven redraw diagnostics (`data-vsmDirty/vsmResident/vsmRedraws/vsmCasters`), shipped by `tools/pack-web.ps1`. Formal `pack-web.ps1 -Quality ultra` package passes `web/verify-player.mjs` and Chrome hardware WebGPU `apple metal-3` (`state=playing`, `vsmDirty=0`, `vsmResident=4`, `vsmRedraws=20`, real shadows visible, no console errors).
- [ ] 3.3 Add visibility masks, multi-light clipping, full request generation from arbitrary depth/frustum and native Metal/Vulkan/D3D12 page atlas paths.
