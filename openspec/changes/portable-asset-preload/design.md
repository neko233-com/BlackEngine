## Context

Wang owns task and cache metadata. Hosts own files, promises, device resources and completed payloads. The scene policy still decides whether simulation may advance.

## Goals / Non-Goals

Unify keyed scheduling and reuse across hosts without running synchronous platform loads in the update callback. No changes to gameplay, asset formats, or graphics quality.

## Decisions

Use a bounded table, increasing tickets, owner-only state and explicit completion. Running cancellations continue occupying a slot until acknowledged. Priority only resolves ties within required or speculative work. Reserve one native lane for demand. Zero workers means cooperative submission with a new budget per event-loop turn. The host must split CPU work or await asynchronous I/O. Path requests reuse Manager events and refs. Cache eviction returns the key to the owning host for release.

## Risks / Trade-offs

Scans are bounded by configured high water marks. A host failing to acknowledge cancelled work leaks a lane. No cross-thread mutation or forced termination. Measure callback gaps separately from GPU execution.

## Validation

The asset path adapter exposes explicit idle history cleanup. The optional native file reader uses Wang Task, a bounded channel and the runtime's immutable file encoding, capped at 1 MiB per file. Metal uses the integer queue and direct platform uploads for large resources.

Tested on macOS arm64 with release compilers 1.0.5 and 1.0.4. Preload (5), AssetPump (8), FilePreloader (3) and AssetManager (9) passed ownership checks, VM and native execution. Real Web exports tested headlessly via the browser binding in Node include standard, baked and project ABI v2 and baked ABI v1. One active async operation, event-loop yielding, stable ordering, cancellation and retries are covered. Web ABI v2 reuses a session. A five-operation warm dispatch started its first operation in 0.6–0.8 ms vs 29–71 ms with a fresh instance in development. This excludes the cold runtime cost. Browser presentation, mini-games and separate Android and desktop player adapters are outside this measurement.

The project consumer pins the same Preload source. Before the iOS change four out of four rapid route tests showed a 32.9–34.8 ms callback interval. In eight final simulator runs the longest of 1,670 battle intervals was 17.421 ms. Timing is measured at the render callback, not at physical display scanout.
