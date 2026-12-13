## Why
Two independent games currently overwrite the same Windows and Android installation. Cache selectors on Windows and web are shared across games.
## What Changes
Persist stable project identity, use it in all platform outputs and isolate installation and update state. Verify concurrent installations and upgrade.
## Capabilities
### New Capabilities
- `project-identity`: project-scoped install, version and cache.
## Impact
Template creation, packaging, installed updaters and runtime cache paths. Existing project builds require explicit identity initialization.
