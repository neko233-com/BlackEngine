## ADDED Requirements
### Requirement: Declarative project Inspector
The native Editor SHALL accept a bounded, single-link project Inspector declaration without running code or following links.
#### Scenario: Customized property
- **WHEN** a single scene node matches configured conditions
- **THEN** bilingual group and field names and guidance apply, while hidden and read-only controls cannot be entered by mouse or keyboard
#### Scenario: Unsafe or malformed input
- **WHEN** a present declaration fails validation
- **THEN** display a warning and use the entire unmodified built-in layout
#### Scenario: Existing editing behavior
- **WHEN** no declaration is present, multiple nodes are selected or the author edits an available value
- **THEN** preserve built-in field availability for absent and multi-selection rules and use normal validation, undo and explicit persistence for edits
