## Why
Web players cannot block on network I/O, hot-replacing source PNGs must refresh loaded content without breaking handles, and large-world/additive scenes need optional multi-scene loading instead of one hard-wired scene.

## What Changes
- Extend `AssetManager` with a Map path index, stats, content generations, host-driven async requests (priority/dedupe/complete/fail/cancel), and watcher polling with hot reload events.
- Add `web/asset_cache.mjs`: async-only network load with sync cache getter, single-flight dedupe, LRU budgets, refresh and polled watch listeners.
- Add optional `src/scene/scene_stack.wang`: additive multi-scene slots, optional groups, sync/async loading, budgets, deterministic composition and hot-refresh generations; keep optional WorldStream for large-world chunks.
- Keep every new module opt-in with no globals and test interpreter/native/Node behavior.

## Impact
`src/assets/manager.wang`, new `src/scene/scene_stack.wang`, new `web/asset_cache.mjs`, tests, docs and interface lock. No player host wiring, editor multi-scene UI or rendering pipeline changes yet.