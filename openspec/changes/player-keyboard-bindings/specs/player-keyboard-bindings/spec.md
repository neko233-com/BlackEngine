## ADDED Requirements
### Requirement: Build-time keyboard map
The engine SHALL validate the entire map and apply sparse integer overrides before gameplay build.
#### Scenario: Invalid map
- **WHEN** file safety, schema, key, uniqueness or integer 0..127 fails
- **THEN** reject the project instead of silently replacing the map
#### Scenario: Configuration drift
- **WHEN** a preview reload changes effective keyboard bindings
- **THEN** require rebuilding instead of shipping stale mappings
### Requirement: Independent game controls
Windows, Web and Android SHALL track keys independently, preserving short taps, clearing stale input on focus loss, and leaving gamepad and pointer controls independent.
#### Scenario: Chords and aliases
- **WHEN** several keys map to an action or a single key maps to movement plus a choice
- **THEN** release of only one alias does not cancel the others, held movement and 3D actions persist, while reset and 2D choices trigger on the aggregate rising edge
#### Scenario: Packaged gameplay
- **WHEN** default and customized templates are built
- **THEN** each supported host uses the effective bindings and accepts the same reserved restart without a script change
