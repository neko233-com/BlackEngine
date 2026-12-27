## Why

Expensive game and editor work needs a way to yield independently of asset I/O or thread support.

## What Changes

- Introduce a Wang owner-driven scheduler with resumable chunks, step and time budgets, priority aging, delays and cancellation.
- Use it for bounded asset dispatch and incremental shortest-path searches. Exercise persistent state in Web and native tests.

## Capabilities

### New Capabilities
- `frame-work-scheduler`: cooperative CPU work across frame callbacks.

## Impact

Runtime, asset integration, game query module, tests and public interfaces. Physics simulation and draw calls keep their existing clocks.
