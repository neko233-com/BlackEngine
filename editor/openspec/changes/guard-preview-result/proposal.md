## Why

A device definition can change between preview and patch without changing the settings revision. A single-node edit can also reject a valid final transform when scale is processed before position.

## What Changes

Advertise an optional patch guard for the exact result bytes. Validate multiple fields together, keep one-node and batch behavior consistent and support common Chinese, Japanese and Korean GLB paths.

## Capabilities

### New Capabilities

- `guard-preview-result` binds a game or scene save to a previewed candidate.

## Impact

Editor command dispatch, source editing, local GLB validation and headless project tests. Existing projects and unguarded arguments retain their format.
