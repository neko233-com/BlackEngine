## ADDED Requirements

### Requirement: Universal ZIP artifact route
The engine SHALL expose a target-parameterized ZIP packaging entry (`scripts/pack-universal.ps1`) reusing `Get-BeDesktopPlan`, `tools/desktop-distribution.ps1 -Action Stage`, `Assert-BeDesktopTree`, and per-entry SHA-256 readback, producing `dist/blackengine-<version>-<target>.zip` with `SHA256SUMS.txt` for `windows-x64`, `macos-arm64`, and `linux-x64`.

#### Scenario: Windows x64 and macOS arm64
- WHEN invoked with `-Target windows-x64` or `-Target macos-arm64` on the matching host
- THEN the ZIP contains the exact planned Full desktop payload with verified SHA-256 entries.

#### Scenario: Linux route deferred
- WHEN invoked with `-Target linux-x64`
- THEN the plan route is available, but this round SHALL NOT validate or produce a Linux release artifact in CI.
