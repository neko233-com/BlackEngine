## Context
Zero means auto, not a saved pixel size. Split and tabbed layouts reuse three request fields: first column, Inspector and bottom allocation.

## Goals / Non-Goals
Keep 2 by 3 as startup and Reset. Name the tabbed option Default. Preserve drag clamping, narrow fallback, selection, slot persistence and window-local scaling. No new dock topology or storage format.

## Decisions
Resolve ratios against the original client using integer half-up rounding. Subtract fixed separators before distributing middle panes. Split left height equally after the toolbar, status and divider. Share limits with drag preview. Distinguish named presets using the unscaled frame, not rounded pixels.

## Risks / Trade-offs
At Full HD reserve space for the IDE button; smaller or heavily dragged layouts prioritize pane minimums. Geometry checks do not prove actual HWND rendering.
