## Why
The lane profile describes ownership but cannot by itself schedule a native game call. Waiting for menus before prefetch also leaves useful preparation time idle.

## What Changes
- Execute gameplay on an owned native lane, with ordered handoff to the Metal host.
- Allow bounded concurrent variant prefetch and reuse the native task pool.
- Keep Web player updates and frame work on a single event loop.

## Capabilities
### New Capabilities
- `native-frame-ownership`: Execution and publication boundaries for player hosts.

## Impact
Runtime scheduling, iOS host, Web updates and headless integration tests.
