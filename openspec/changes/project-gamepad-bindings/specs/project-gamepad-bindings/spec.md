## ADDED Requirements

### Requirement: Controller-specific action masks
All gameplay targets MUST apply project-defined standard controller bindings before combining input sources, preserving the existing fixed-step gameplay ABI.

#### Scenario: Missing or partial map
- **WHEN** a project omits the file or individual keys
- **THEN** missing controls use standard values and previously unused controls stay inactive unless configured

#### Scenario: Simultaneous controls
- **WHEN** multiple physical controls supply the same action or a multi-action mask
- **THEN** releasing one alias preserves other held sources, short taps reach only the first simulation tick and physical analog hysteresis is independent of remapping
- **AND** only the existing menu/select chord sets controller reset

#### Scenario: Invalid map
- **WHEN** a provided map is malformed, oversized, linked, duplicated, out of range or uses unknown fields
- **THEN** reject the build rather than silently selecting defaults or generating unchecked source
