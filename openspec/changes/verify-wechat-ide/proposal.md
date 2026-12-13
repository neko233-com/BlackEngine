## Why
A local-only export passed inspection, but the installed IDE rejected open with AppID error 10 and process exit 0.
## What Changes
Add explicit preflight and optional local IDE handoff without credentials or uploads.
## Capabilities
### New Capabilities
- `wechat-ide`: local export handoff
## Impact
New developer scripts only; plain exports remain offline.
