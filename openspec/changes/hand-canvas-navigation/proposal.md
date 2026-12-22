## Why
The card collection needs the same selection and cancellation rules for a keyboard, a pointer and a safe-area layout.
## What Changes
Add a standalone example with a shop, inventory and overlapping hand, reusing the engine canvas and UI events. Keep business rules outside engine modules.
Let a player inspect a selected item at a larger size without spending gold or playing a card.
## Capabilities
### New Capabilities
- `hand-canvas-navigation` exercises focus, capture and item moves at HD and 4K.
## Impact
HandCanvas and ChronoArena share AppKit focus sampling in examples/input. Canvas.RtAnchored snapshots each vector independently. Its call signature is unchanged. Callers that previously edited a source vector after construction should edit the resulting RectTransform instead.
