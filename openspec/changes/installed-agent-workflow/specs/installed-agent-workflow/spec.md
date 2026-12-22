## ADDED Requirements

### Requirement: Installed project tools

A desktop installation MUST resolve native project inspectors from its own verified inventory. A Full installation MUST support a portable Git package plan and a project WBC build without requiring a development checkout.

#### Scenario: Project outside the installation

- **WHEN** a developer creates an external Demo3D under a path containing spaces and Chinese characters
- **THEN** GLB inspection, the scene mesh bindings and a Git dependency plan are available without Git on PATH
- **AND** the package preview leaves the project unchanged

#### Scenario: Player module receipts

- **WHEN** an unchanged high-strip gameplay project is built twice in different output directories
- **THEN** the WBC image is complete and the second build reports a content-addressed cache hit
- **AND** a corrupted candidate inventory fails compatibility checking

#### Scenario: Missing desktop capabilities

- **WHEN** a template command requires omitted test fixtures or platform scripts
- **THEN** the command diagnoses the missing requirement before writing a build directory

### Requirement: Agent diagnostics

The native and VM Agent MUST return one structured error for a malformed JSON request before dispatch.

#### Scenario: Incomplete batch

- **WHEN** a JSON batch has a valid first operation but no closing array delimiter
- **THEN** the Agent reports the JSON error and no operation runs

### Requirement: Session-owned frames

New gameplay projects MUST update per-session pose and sprite buffers in place without returning a borrowed list.

#### Scenario: Two sessions

- **WHEN** one player advances and resets while another stays idle
- **THEN** an existing local view reflects both updates and the second session retains its original frame
