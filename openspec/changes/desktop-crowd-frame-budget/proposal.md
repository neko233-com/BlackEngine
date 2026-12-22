## Why

The previous five-actor experiment reduced command count without a corresponding frame-time improvement. Submission, GPU queue pressure, vertex work and presentation need separate evidence across more than one engine consumer.

## What Changes

- Add reusable indexed submission, GPU timing and skinned crowd rendering utilities.
- Measure a fixed-resolution high-detail character crowd and an independent BlackEngine player with its own assets.

## Capabilities

### New Capabilities
- `desktop-crowd-frame-budget` — verified crowd scaling and stage attribution.

## Impact

Desktop GL users, render modules, ChronoArena and the sibling character template. Benchmarks are opt-in and private art stays local.
