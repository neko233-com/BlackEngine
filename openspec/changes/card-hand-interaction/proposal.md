## Why

The portrait card demo shows a selected pose, but an input source cannot yet select and play an individual card from an overlapping fan.

## What Changes

- Add deterministic single-pointer input, cancel and three-lane play rules to the independent CardBattle template.
- Reuse the template's original card renderer for a portrait preview and capture reproducible frames.

## Capabilities

### New Capabilities

- `card-hand-interaction` renders and controls a playable hand in the CardBattle sample.

## Impact

Only ../BlackEngine-template-CardBattle source, tests, docs, demonstration resources and local screenshots. No engine contract changes.
