## Why
Duo can host two native players, but neither player connects to the optional test relay. Scripted clients cannot prove that actual player input moves the other view.

## What Changes
- Add explicit local frame and state test modes to Windows profile launches.
- Keep normal player invocation and offline saves independent of test sessions.
- Keep passive snapshot observers alive while snapshots are being delivered.

## Capabilities
### New Capabilities
- `native-duo-sync`: Opt-in local multiplayer tests with actual windows.

## Impact
Windows project builds with profile support, the local relay and the adjacent Editor. No new project assets or language features.
