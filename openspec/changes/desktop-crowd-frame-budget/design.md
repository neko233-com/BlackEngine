## Context

The existing path repeats full skinning and vertex processing on every pass. Present latency includes scheduling and driver backpressure.

## Goals / Non-Goals

Measure completed work separately from queue submission. Keep exact and reduced-detail options distinct. No extrapolation to other platforms.

## Decisions

- The timer library exposes asynchronous completion data and explicit capability reporting. A synchronized diagnostic uses CPU wall time and is separate from regular runs.
- Index immutable interleaved vertices by bit identity. A separate distance mesh may collapse vertices; never report its results as full detail.
- Keep samples at one resolution. Count visible actors using GPU readback outside timed sections. Test a second renderer with independent art.

## Risks / Trade-offs

Buffer reductions need not translate to proportional GPU savings. Detail changes require separate images. Timer queries are optional on some desktop drivers.
