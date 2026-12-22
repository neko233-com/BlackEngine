## ADDED Requirements

### Requirement: Editor state uses the current Wang ownership contract

The native Editor SHALL use the current Wang language without disabling borrowing, move or escape checks. Supported edits SHALL preserve state identity when subsequent frames depend on it.

#### Scenario: Edit an owned component

- **WHEN** an inspector, property panel or scene handler applies a user edit
- **THEN** the owner updates its own state and the next read observes the intended value without retaining a caller-owned temporary

#### Scenario: Validate the Editor entry

- **WHEN** the Editor is checked with the current compiler
- **THEN** the result includes all linked engine modules and identifies any blocking external diagnostic without rewriting dependency locks or suppressing errors

### Requirement: The Editor uses the selected Wang compiler consistently

The Editor SHALL use the shared compiler resolver and SHALL preserve the verified toolchain boundary of an installation.

#### Scenario: Development compiler selection

- **WHEN** a source checkout has no explicit compiler argument or `WANG_EXE`
- **THEN** the resolver selects only the sibling `wang/target/release` executable for the host and fails if it is missing
- **AND** requesting an emitter capability check leaves compiler selection unchanged

#### Scenario: Invalid override

- **WHEN** a developer selects a missing compiler file
- **THEN** the command fails before compilation without using a different binary

#### Scenario: Installed compiler selection

- **WHEN** a caller supplies an external compiler path in an installed tree
- **THEN** the resolver returns the compiler verified against the installed manifest or reports a verification failure

### Requirement: Asset commands preserve validated destinations

The Editor host SHALL verify the complete project-relative source and destination before constructing script arguments.

#### Scenario: Rename and move use distinct target forms

- **WHEN** an asset is renamed within its original directory
- **THEN** the host passes only the quoted new filename to the rename script
- **AND** a move retains the complete validated destination

#### Scenario: Invalid rename

- **WHEN** the supplied target differs from the destination reconstructed from the source folder and new filename, or exceeds the sidecar budget
- **THEN** the host rejects the request before script execution
