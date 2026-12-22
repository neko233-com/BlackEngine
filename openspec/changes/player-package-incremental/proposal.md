## Why

Cached gameplay packaging still starts several guarded tools on each build. Measure those costs separately and reduce repeated work for unchanged projects.

## What Changes

- Add a lease-isolated ModuleGarden measurement for warm cache hits and cold compilation.
- Reduce repeated startup in the measured build path while retaining content hashing, dependency checks and inventory regeneration.

## Capabilities

### New Capabilities

- `player-package-incremental` measures and verifies the guarded gameplay archive build.

## Impact

The build entry is `tools/build-wanglib.ps1`. The opt-in measurement uses the existing cache tests. Project files, locks, distribution formats, platform packagers and runtime activation stay unchanged.
