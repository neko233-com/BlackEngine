## Why

The hand can be replayed headlessly but native input and GPU composition need a reproducible test.

## What Changes

Add an optional standalone Wang GUI example with a bounded self-test and GPU readback.

## Capabilities

### New Capabilities

- `card-hand-window` runs the portrait hand in a native interactive window.

## Impact

Only the sibling CardBattle repository under examples/HandWindow. Use the same wang-gui Git tag and commit as the BlackEngine editor. No parent package changes.
