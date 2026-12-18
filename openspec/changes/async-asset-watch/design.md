## Decisions
- Web I/O is async-first; `getSync` only reads already-loaded cache entries and never blocks. Node tests use deterministic mock fetch.
- Priority queues are pure arrays; next request is highest priority then lowest id. Path dedupe keeps one queued request per path; cached async requests complete immediately and acquire a reference.
- Watcher fast path compares stamp/bytes before hash; equal hash is a metadata touch (0) and content changes preserve handles/refs while bumping generation and events. Budgets fail without dropping old content.
- SceneStack stores slots keyed by id in a Map, composes enabled loaded slots by stable (order, insertion) sort, and keeps optional groups independently toggleable. Large-world chunk streaming remains the existing opt-in WorldStream module.
- `web/asset_cache.mjs` uses Map insertion order for LRU, an in-flight map for single-flight dedupe, and caller-pumped `pollWatches` without hidden timers.

## Ownership
`src/assets/manager.wang` owns generic asset cache/async/watch state. `web/asset_cache.mjs` owns web fetch cache behavior. `src/scene/scene_stack.wang` owns additive scene composition. `docs/asset-loading.md` and `docs/interface-lock.md` define contracts.

## Risks
OS file watching, background fetch threads and rendering/GPU uploads are host responsibilities; player and Editor wiring still needs separate work and foreground/device validation.