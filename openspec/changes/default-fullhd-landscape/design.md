## Context

Game logic, internal rendering resolution and the physical client have different coordinate spaces.

## Goals / Non-Goals

Use a landscape Full HD raster for new games. Retain deliberate device orientations and diagnostic fixtures.

## Decisions

The template maintainers own geometry projection, the Windows adapter writes into the caller's bounded display buffer, and sample hosts use explicit Full HD dimensions. Project guidance selects the system UI language before applying fallback. The engine leaves existing settings alone.

## Risks / Trade-offs

Larger buffers increase memory and frame time. Keep the raster allocations in the persistent view. Windows hardware verification remains separate from macOS tests.
