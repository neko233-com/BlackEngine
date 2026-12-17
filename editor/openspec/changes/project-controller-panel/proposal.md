## Why
The engine already ships custom controller maps, but editing raw numeric masks is error-prone.
## What Changes
Add a localized native Gamepad category to Project Settings on gameplay projects. Allow editing all 18 controls as combinations of seven action bits, with independent draft/history and safe explicit persistence.
## Capabilities
### New Capabilities
- `project-controller-panel`: author be.gamepad/1 from the Editor
## Impact
Editor only; no new binding protocol. Verify compatibility with adjacent BlackEngine tools and actual exports.
