## Context

Both demos implement local software renderers. Their metrics describe these renderers only.

## Goals / Non-Goals

Preserve gameplay snapshots and tracked images while adding review images. No packaging or GPU claims.

## Decisions

Use owning objects for pixel, draw-list and PNG mutation. Test compact images with the VM. Produce review images in the native entry points. Keep original scene poses so readers can compare the framing.

## Risks / Trade-offs

Visual changes alter the review frame hash. Verify independent renders, file headers and visible content. Windows and Linux need native runs on those hosts.
