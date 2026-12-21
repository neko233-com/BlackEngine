## Why

A hand should communicate each card’s element and motion while leaving the portrait and costs legible.

## What Changes

- Add an opt-in real-time overlay to the standalone HandWindow example using Wang and the existing wang-gui OpenGL context.
- Give eight cards independently phased emitters, curved trails and gemstone glints.
- Add an isolated capture probe and a release/state restoration check.

## Capabilities

### New Capabilities

- `card-enchant-effects` provides time-driven decorative overlays.

## Impact

Only the sibling CardBattle example module, its independent probe and this specification. No gameplay state, engine ABI or wang-gui changes.
