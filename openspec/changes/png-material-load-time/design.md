## Context

The existing PNG path checks chunk order, CRC, bounds, Adler-32 and row filters. The inflater checks the stream's distance window, destination size and work limit. Preserve all of these gates.

## Goals / Non-Goals

Measure first-load CPU work separately from disk, GPU, model binding, editor updates and CRC validation of final test pixels. No texture conversion at import, resolution reduction or asset redistribution.

## Decisions

Use the same native compiler and a private instrumented copy for both variants. Measure in A/B then B/A order. Check the RGBA byte count and checksum outside the timed sections. Do not assume a speedup on unmeasured hosts.

## Risks / Trade-offs

Overlapping DEFLATE matches must read bytes produced earlier in the same match. A general overlap-safe memory copy would read the wrong bytes. Any 16-byte copy must read a fully written packet at an equivalent phase of the original period. Test short periods, packet boundaries and tails directly.
