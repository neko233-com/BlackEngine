## Why
Gameplay authors need a fast iteration loop without implicitly granting an open document permission to execute subsequent code edits.
## What Changes
Add an explicit per-session opt-in for trusted Windows gameplay code watching. Keep normal Live data-only after launch.
## Capabilities
### New Capabilities
- `trusted-code-live`: guarded gameplay watcher UI and launch policy.
## Impact
Wang UI, fixed engine script arguments and disposable Windows GUI probes only.
