## ADDED Requirements

### Requirement: Android rolling diagnostics
The Android player MUST preserve sanitized UTF-8 diagnostics in app-private storage with at most 5 MiB per file and seven archives plus current.

#### Scenario: Rollover
- **WHEN** another record would exceed the bound, a new local date begins or a new process opens the log
- **THEN** start a new file and prune only excess matching archives

#### Scenario: Protection
- **WHEN** a network exception contains a URL or payload or private storage becomes unavailable
- **THEN** no sensitive values are persisted and gameplay remains operational
