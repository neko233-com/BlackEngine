## ADDED Requirements

### Requirement: Check-only update discovery
`be update check` SHALL query GitHub Releases for `neko233-com/BlackEngine`, resolve the current host platform/arch to exactly one release asset (Windows x64 `windows-x64`, macOS arm64 `macos-arm64`, Linux x86_64/arm64 `linux-x64`), and print current version, latest tag, update availability, selected asset name, download URL, and SHA-256. It SHALL NOT download, install, modify files, or start any service.

#### Scenario: Up-to-date installation
- WHEN the latest release tag equals the local version
- THEN `updateAvailable=false` is reported and no file is written.

#### Scenario: Linux route is known but deferred
- WHEN `be update check` runs on Linux PC
- THEN the route is reported with `packaged=false, verified=false` and a clear notice that Linux release packaging and validation are deferred; no install is attempted by default.

### Requirement: Explicit install and verified replacement
`be update latest` and `be update <version>` SHALL execute only when explicitly invoked by the user. They SHALL verify the downloaded archive against SHA-256 from `SHA256SUMS.txt` or the release digest before replacing files, record the previous version in `.be/update/history.json`, keep a recoverable backup, refuse installation while an Editor or build worker is running, and perform replacement atomically.

#### Scenario: Explicit latest install
- WHEN a user runs `be update latest` and the hash check succeeds with no running Editor
- THEN the new version is installed atomically and the previous version is recorded for rollback.

### Requirement: Rollback
`be rollback` without a version SHALL restore the immediately previous version; `be rollback <version>` SHALL restore that exact version from local backup or verified download.

#### Scenario: Hash mismatch refusal
- WHEN a downloaded asset hash differs from the release checksum
- THEN the command deletes the staging copy, exits 5, and leaves the installed files untouched.

#### Scenario: Offline rollback
- WHEN a user calls `be rollback` after an explicit update and the previous backup is intact
- THEN the previous version is restored and `history.json` records the rollback without needing network access.

### Requirement: No credentials in project or export
GitHub API tokens, remote build passwords, and build credentials SHALL be accepted only via environment variables or explicit local config outside project sources, and SHALL NOT be written into projects, exports, or release archives.

#### Scenario: Credential isolation
- WHEN a user sets `BE_GITHUB_TOKEN` or configures a custom remote build password
- THEN no token or password appears in project files, player exports, or `dist/` release archives.
