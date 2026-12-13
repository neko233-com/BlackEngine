## Why
Changing a movement rule or HUD currently requires closing the game and starting from scratch. A local author must be able to iterate on Wang source while preserving scored, nested gameplay state.

## What Changes
Add an explicit trusted-source preview feature, distinct from both data-only Live and every distribution package. Compile projects to native code on Windows, transfer a bounded typed state snapshot between local instances, commit only a validated candidate and report rejection without losing the active session. Exercise the same state ABI with browser-only WebGPU tooling.

## Capabilities
### New Capabilities
- native-gameplay-reload: opt-in local development iteration

## Impact
New local tools and preview ABI only. No executable channel in BE1..5, installed games, mobile packages or ordinary previews.
