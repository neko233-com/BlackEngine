## Why
A browser HTML export cannot run in the WeChat or Douyin game VM. The platform package must contain actual project gameplay, not a WebView or a hand-written substitute.

## What Changes
- Offer explicit local demo2d exports for the two platform IDEs.
- Reuse isolated gameplay and asset cooking, package a CommonJS host, and reject unsupported profiles before publishing.
- Support project-owned platform IDs or a local-only unbound package.

## Capabilities
### New Capabilities
- `mini-game-export`: isolated local project export for wx and tt.
### Modified Capabilities

## Impact
BlackEngine build scripts, docs, opt-in web compiler branch and package tests. Runtime and Editor actions have separate owners. No account operation, preview upload, cloud release or changes to the demo repositories.
