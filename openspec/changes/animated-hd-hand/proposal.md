## Why

An HD output can still show jagged type, static portraits and low-resolution decorations. Starfall needs visible motion on both sides of the table, a way to inspect single cards, and a reproducible test separate from the physical monitor size.

## What Changes

- Make the native hand example render to portrait HD by default with explicit 4K presentation and capture.
- Draw eight original illustrated cards and a matching table using scaled, mip-filtered textures and scripted effects.
- Keep the deterministic rules, validate art against the deal and compare fixed-time pictures.

## Capabilities

### New Capabilities
- `animated-hd-hand` covers the native sample and its integrated evidence.

## Impact

Implementation belongs to BlackEngine-template-CardBattle/examples/HandWindow. The engine tracks the public sample, its dependency boundary and acceptance. Existing headless replays and the editor keep their current dependencies.
