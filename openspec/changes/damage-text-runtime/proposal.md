## Why
An Inspector attachment only matters if real damage goes through the selected Wang script and reaches the native sprite batch. Keep the example opt-in and independent of the pinned demo.

## What Changes
- Generate a 2D project with an editable BMFontComp233, a hero attachment and a ten-glyph damage prefab.
- Route gameplay hits and fixed ticks into a session-local pool; draw numbers in world space before the HUD.

## Impact
Only new projects produced by tools/new-damage-game.ps1. No host ABI or default template changes. The separate prefab staging change owns script selection, validation and the binding generator.
