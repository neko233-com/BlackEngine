## Decisions

The cull shader writes compact draw records into binding 4. A cluster record is 48 bytes: `min_error` (xyz bounds + error), `max_id` (xyz bounds + id) and `draw` (indexCount, firstIndex, baseVertex, reserved). Each visible cluster writes `DrawIndirect(indexCount, 1, firstIndex, baseVertex, 0)`. The host builds an index buffer with six entries per cluster where each value is `clusterId*6 + corner`; the render vertex shader derives the cluster id and corner from `vertex_index`. This avoids non-zero `firstInstance` (unsupported/ignored on some WebGPU paths) while still drawing only compacted visible records.

`web/virtual_geometry.mjs` owns the WebGPU compute pipeline, render pipeline, buffers, bind group, readback and `encode`/`render` calls. It exposes `cullReference` implementing the same forward + cone math in double precision. `web/virtual-geometry-smoke.html` uploads four clusters (visible, lateral, behind, over error limit), renders to a 64x64 RGBA8 texture and checks count, ids, draw record and pixel colors; `window.__vgReport`/`#result` gives one JSON line. `web/player.mjs` only loads the module and assets when the canvas has `data-virtual-geometry`, and encodes the compute + indirect render pass into the same scene target after the base pass, preserving post-processing order.

`FileSource` stats `<root>/page-<id>.vgp` before `Sys.FsReadByteBuf` so missing files return empty bytes rather than aborting the host. `loadPagesAsync` deduplicates ids, preserves first-request order, bounds concurrency to 1..64 and rejects empty payloads; `createFetchPageLoader` maps page ids to files and rejects HTTP errors.

## Risks / Trade-offs

The player overlay uses a fixed demo camera and requires explicit `virtual-geometry.wgsl`/`virtual-geometry.json` assets; it is an opt-in integration hook, not automatic BE2 scene conversion. The smoke page uses a 64x64 offscreen target, not the shipped player layout. File reading is synchronous behind `PageSource`; async fetch is verified in Node with controlled delays, not against a production CDN. Windows has no run evidence in this environment.
