## Decisions

A page key packs clipmap level and signed x/y page coordinates into one int64 with fixed offsets. Requests are validated before any cache mutation. Dedupe keeps the first request per key, then stable insertion sort orders by descending priority and ascending key.

Physical slots are a fixed list initialized to -1. Hits mark `last_used=frame`. Misses take an empty slot, or the least-recently-used resident page that is not requested in the current frame; ties pick the lowest slot. If all slots are requested and a new page misses, the request is counted as rejected rather than evicting a live page. `VsmClear` resets slots/maps/frame; cumulative counters on the cache are preserved until explicitly reset by caller replacement.

## Risks / Trade-offs

The planner does not generate requests from lights/geometry and does not know page content versions; callers must invalidate/request pages when shadow producers change. `last_used` is frame-based, not wall-clock. A full physical atlas can reject pages under the current request set; a later priority/clipmap policy may add reservation or fallback.
