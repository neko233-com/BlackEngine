## Why

A player can move stable items between three shelves but cannot resume a session after closing the window. This blocks save and replay validation for the collection example.

## What Changes

Add an explicit local save and load action in HandCanvas. Cover a manual save, a fresh process, rejected reads and a continued turn. No background writes or changes to the engine save format.

## Capabilities

### New Capabilities

- `hand-collection-save` preserves one collection and restores it on explicit request.

## Impact

Only the HandCanvas example, its local save file, guard-based verification and documentation change. No new dependency or network access.
