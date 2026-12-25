## Why

Virtual Shadow Maps need bounded page allocation and deterministic eviction before GPU atlas/render work can be integrated. The engine currently has shadow maps but no virtual page planner.

## What Changes

- Add `src/render/VirtualShadowMap.wang`: validated VSM config, page keys/requests, priority ordering, dedupe, resident cache, LRU eviction, explicit rejection and frame statistics.
- Integrate VSM fields into quality tiers (`virtual_shadow_map`, `vsm_virtual_pages`, `vsm_physical_pages`).
- Document the control-layer contract and remaining GPU work.

## Capabilities

### New Capabilities

- `virtual-shadow-map` defines bounded virtual page planning and cache behavior.

## Impact

This is a CPU planner/reference; it does not create a GPU virtual depth atlas, render pages, generate visibility masks or sample shadows. Those remain explicit follow-ups.
