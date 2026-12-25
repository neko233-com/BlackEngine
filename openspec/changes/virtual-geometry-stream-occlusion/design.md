## Decisions

Pages group consecutive clusters and store the triangle span they reference. The binary container is little-endian with a 48-byte header, 88-byte cluster records and 48-byte triangle records. Every int64 field is zig-zag encoded so negative Q16 bounds round-trip without sign-extension ambiguity. `DecodePage` validates magic, version, ranges, record consistency and exact byte length before returning data.

`Streamer.Step` is transactional: it validates wanted page ids, plans evictions and loads against `budget`, `maxLoads` and `maxUnloads`, calls `PageSource.Read` and decodes every candidate page, then commits resident ids, counters and bytes only if all candidates are valid. Unknown pages, short/failed payloads or bad headers return `-1` and preserve the previous resident set and counters. Hosts own actual file/network IO through `PageSource`; the streamer never reads files directly.

`VgOcclusion` stores a grid of nearest occluder forward distances in Q16; `-1` is empty. `SelectOccluded` projects all eight cluster corners using the existing camera position, direction, tan half-angle and aspect. It culls a cluster only if all corners are inside the viewport and every cell of the projected pixel rectangle contains an occluder strictly closer than the nearest cluster corner. Any uncertainty keeps the cluster visible. Depth entries are written by the host; the module does not rasterize scene geometry.

## Risks / Trade-offs

CPU occlusion scans the projected rectangle and is suitable as a reference/test path, not a production GPU HZB. Page streaming is synchronous per step; async file reads, decompression, prioritization and renderer upload remain host/renderer work. A page may include triangle spans referenced by ancestor clusters, so byte estimates include those spans rather than only unique leaf triangles.
