## ADDED Requirements

### Requirement: Unified headless CI build contract
The engine SHALL provide a non-interactive CLI entry (`be ci`, `tools/be-build.ps1`, backed by `src/tools/BuildCli.wang`) that executes the same allowlisted job schema as the remote build service without starting the Editor. Every invocation SHALL emit one-line JSON on stdout and use stable exit codes: 0 success, 2 invalid input, 3 platform/policy refusal, 4 build failure, 5 network/update failure.

#### Scenario: CI plan on any development host
- WHEN CI runs `be ci plan --target windows-x64` on Windows x64 or macOS arm64
- THEN the command prints the release plan JSON without touching toolchains or artifacts and exits 0.

#### Scenario: Headless pack without Editor
- WHEN CI runs `be ci pack --target windows-x64` on a Windows x64 host
- THEN the command stages, archives, verifies SHA-256 and writes `dist/blackengine-<version>-windows-x64.zip` plus `SHA256SUMS.txt`, without opening any window or Editor process.

#### Scenario: Unsupported target refusal
- WHEN a job requests a target whose real pack gate is unavailable on the current host
- THEN the CLI returns exit code 3 with an explicit reason (no silent downgrade or stub artifact).

### Requirement: Remote worker uses the same contract
The remote build worker SHALL invoke `tools/be-build.ps1 -Job <job-directory>` for each queued job, so remote and CI executions produce identical status fields, log capture, artifact checksums, and policy decisions.

#### Scenario: Job record lifecycle
- WHEN a queued job is picked up
- THEN `status.json` transitions `queued -> running -> succeeded|failed`, captures bounded stdout/stderr, records artifact file name and SHA-256, and never leaves a partially written status file visible to readers.
