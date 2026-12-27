## Why

A render callback must never join speculative work. Path requests, native resources and Web fetches need the same admission, priority and late-result rules even without an OS worker pool.

## What Changes

- Add a bounded, host-driven Wang dispatcher and residency bookkeeping.
- Bind the existing asset manager and Web loader to it. Consume the same source through the native AOT boundary in a separate project.
- Preserve explicit platform I/O, native graphics ownership and existing Web integrity checks.

## Capabilities

### New Capabilities
- `portable-asset-preload`: cooperative or parallel asynchronous dispatch and bounded retained resources.

## Impact

Engine asset modules, tests, Web player and export staging, public contract. No mandatory worker, rendering backend or code download for native hosts.
