## ADDED Requirements

### Requirement: Dependency graph JSON output
Wang CLI SHALL emit compact machine-readable dependency graphs via `wang package-graph PATH --json`, including portable location identities and optional declarations. The BlackEngine wrapper SHALL validate format, uniqueness, entry and import targets before returning the JSON.

#### Scenario: Valid engine graph
- **WHEN** `tools/package-graph.ps1 -Path .` runs on the repository root
- **THEN** it exits zero and emits `wang-package-graph/1` JSON with a resolvable entry and import targets

#### Scenario: Invalid path
- **WHEN** the wrapper is given a missing directory
- **THEN** it exits non-zero without emitting a graph
