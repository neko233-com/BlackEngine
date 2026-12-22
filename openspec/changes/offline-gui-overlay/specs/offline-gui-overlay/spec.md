## ADDED Requirements

### Requirement: Immutable offline binding
The build SHALL check the installed GUI against the consuming project's original Git pin and the trusted bundle digest, then provide a local path binding only in a leased staging directory.

#### Scenario: Verified input
- **WHEN** a matching provisioned GUI and a supported entry are available
- **THEN** the build can use the local path without Git, preserving the original manifest, lock and source

#### Scenario: Rejected input
- **WHEN** the binding is inconsistent, an input is linked or outside the source boundary, or copied content changes
- **THEN** the stage fails closed and the build must not publish that result

### Requirement: Stable cache identity
The cache SHALL index original source identities and verified inputs independently of temporary paths.

#### Scenario: Unchanged repeat
- **WHEN** the editor probe and demo are each built twice from unchanged verified content
- **THEN** the second build of each can reuse a validated native artifact without staging another source copy
