## ADDED Requirements

### Requirement: Editor startup remote build listener
When the Editor is launched through `scripts/editor.ps1`, the engine SHALL start a built-in remote build HTTP service according to `<engine>/.be/remote-build.json` (default `enabled=true`, `bind=0.0.0.0`, `port=6571`, `password=root`). The service SHALL stop when the owning Editor exits and SHALL release its listening socket.

#### Scenario: Default editor launch
- WHEN a developer starts the Editor with no remote build flags and no config file
- THEN an intranet-reachable HTTP service listens on port 6571 with password `root`, prints its endpoint and a clear default-password warning, and exits when the Editor closes.

#### Scenario: Disabled or custom configuration
- WHEN `.be/remote-build.json` sets `enabled=false` or supplies a custom `password`, `port`, `bind`, or optional `token`
- THEN the service is not started or starts with exactly those settings, and the default password is never used when a custom password is configured.

### Requirement: Password authentication and bounded HTTP surface
The service SHALL require HTTP Basic authentication (`root:<password>`) or an exact `X-Build-Token` match for every endpoint except `GET /health`. Comparison SHALL be constant-time over fixed-length buffers. It SHALL accept only `GET` and `POST`, only exact allowlisted routes, a request body no larger than 64 KiB, and SHALL reject path traversal, unknown routes, and methods not allowed with 400/401/404/405.

#### Scenario: Wrong or missing password
- WHEN a client sends a job request with no credentials or a wrong password
- THEN the service returns `401 Unauthorized` with `WWW-Authenticate: Basic realm="BlackEngine Build"` and creates no job.

#### Scenario: Unknown route or oversized body
- WHEN a client requests an unknown path, a `..` path segment, or sends a body larger than 64 KiB
- THEN the service refuses with 404/400 and creates no job.

### Requirement: Allowlisted asynchronous jobs
The service SHALL accept `POST /jobs` with JSON containing an allowlisted `action` (`plan`, `pack`, `project`, `verify`) and optional bounded `target`, `version`, `project`, `msi`, `withModel`, `withDownloader` fields. It SHALL reject script paths, command strings, and unknown keys, persist a bounded job record under `<engine>/.be/remote-build/jobs/<id>/`, and return `202 Accepted` with a job id.

#### Scenario: Valid queued job
- WHEN a request contains only `{"action":"plan","target":"windows-x64"}`
- THEN the service stores a bounded job record and returns `202 Accepted` with a stable job id.

### Requirement: Job status and artifact download
`GET /jobs`, `GET /jobs/<id>`, `GET /jobs/<id>/log`, and `GET /jobs/<id>/artifact` SHALL expose only records belonging to the service root, with SHA-256 recorded for produced artifacts.

#### Scenario: Remote pack from another computer on the LAN
- WHEN a colleague POSTs `{"action":"pack","target":"windows-x64"}` with valid credentials to `http://<editor-host>:6571/jobs`
- THEN the service returns a job id immediately, a worker executes the same headless CI contract, status advances `queued -> running -> succeeded|failed`, and `GET /jobs/<id>/artifact` returns the ZIP with its SHA-256 checksum.

#### Scenario: Arbitrary command rejection
- WHEN a request includes `script`, `command`, `argv`, or an unknown action
- THEN the service returns 400 and no worker process is started.
