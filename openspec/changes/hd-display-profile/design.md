## Context

The software renderer uses int64 channel lists and float64 depth. Native PNG captures should avoid full-frame lists at UHD.

## Goals / Non-Goals

Resolve a pure display profile, reject unsafe values before allocation, and render HD and 4K on this host. Do not assume hardware or OS display support.

## Decisions

Preserve full-frame projection and shadow coordinates when drawing reusable horizontal bands. Keep a packed RGBA staging buffer and encode through Wang png. Limit post-processing to full frames that fit the post budget so bloom and vignette retain their original neighborhoods.

## Risks / Trade-offs

The shadow pass runs per band. Encoded PNG and RGBA storage still scale with pixel count. Payload accounting excludes runtime overhead. Compare full-frame and banded HD results, verify 4K output dimensions and check bench contracts by source inspection.
