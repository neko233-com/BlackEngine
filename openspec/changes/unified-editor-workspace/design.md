## Context

The Windows editor owns its window, GPU resources and player child windows. The game project owns its scene, scripts and assets. Personal layout state must stay outside both.

## Goals / Non-Goals

Keep the original one Scene and one Game startup layout. Preserve project isolation and reproducible template creation. This change does not implement arbitrary nested docking or full CSS.

## Decisions

Use a Git tree import with both parents so the original editor can be audited by commit ID. Move template inputs into a hash-checked, local catalog. Resolve style rules once per revision. Draw, pick and place player windows from one reusable plan. Commit a tab drop only on release. Keep the headless contract isolated in a leased test directory.

## Risks / Trade-offs

The private GUI package and fonts are required for the real desktop build. Recording tests cannot validate HWND ownership, font metrics or GPU rendering. A retired remote must retain the only copy of any unmerged work until migration has been verified.
