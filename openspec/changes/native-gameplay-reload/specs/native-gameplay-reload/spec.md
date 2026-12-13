## ADDED Requirements
### Requirement: Explicit local code reload
The development host MUST require explicit opt-in for observing trusted Wang code. It SHALL keep installed games, remote updates and data-only previews separate.
#### Scenario: Compatible code save
- **WHEN** a trusted project changes its gameplay implementation with the same supported state schema
- **THEN** the next successfully compiled and validated generation runs in the existing player, with its current simulation data and speed intact, without recompiling the renderer
#### Scenario: Invalid source or candidate
- **WHEN** a source, schema, binary digest, snapshot or trial frame is invalid
- **THEN** retain the previous working game and allow a later corrected generation
#### Scenario: Outside a trusted session
- **WHEN** a distribution build or default data-only preview is generated
- **THEN** do not embed the development loader or subscribe to source edits
### Requirement: Session transfer
The snapshot codec SHALL preserve numeric bits, classes, nested arrays, field names and shared subobjects across module boundaries without exchanging native pointers.
#### Scenario: Bounded snapshot
- **WHEN** state is inconsistent, cyclic, truncated or exceeds fixed limits
- **THEN** reject the operation without replacing the previous game
