## Context
Only trusted library code is statically built into Editor. Project JSON remains data.

## Goals / Non-Goals
Render a bounded front view around the emitter, not a scene camera preview. Do not run gameplay, write files, start Play or change the undo stack when inspecting time.

## Decisions
- Import the engine package at compile time. Include the exact manifest and both Wang sources in MSI and verify the staged build.
- Cache the simulation at the current tick, rebuild on backward seeks and draft changes. Bound both the timeline and sampled drawing cost. Show the number of actual live particles separately.
- Root owns panel, library use, UI tests and docs. Packaging agent owns WiX, source package and installer validation.

## Risks / Trade-offs
An emitter-relative view ignores location and scene depth. Require full Play for layout review.
