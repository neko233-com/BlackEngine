## ADDED Requirements

### Requirement: Packaged combat configuration
ChronoArena SHALL use a GUID-referenced EnemyStats DataAsset imported through the existing asset library for its primary enemy's damage.

#### Scenario: Edit and relocate a configuration
- **WHEN** the Agent CLI changes damage to 37 and the asset and its sidecar move to another name before import
- **THEN** the native player SHALL reduce a stationary player's health from 100 to 63 on the first hit without reading the authoring file

#### Scenario: Broken content
- **WHEN** the GUID cannot be resolved during import or the indexed object is missing at startup
- **THEN** the affected operation SHALL fail with a diagnostic identifying the missing reference or object

#### Scenario: Replay compatibility
- **WHEN** the historical 480 tick input replay runs
- **THEN** it SHALL retain the baseline hash and input trace

#### Scenario: Incremental combat import
- **WHEN** a developer explicitly imports combat data into an existing native stage
- **THEN** the importer SHALL verify existing object digests, reuse identical objects and leave an unchanged index untouched
- **AND** the import SHALL neither build nor launch the player

#### Scenario: Wire data and live records
- **WHEN** the player or CLI processes an EnemyStats document
- **THEN** the document codec SHALL operate on owned data with no live database dependency
- **AND** registered assets and previously acquired live references SHALL continue to observe database reloads

### Requirement: Preview and publish one combat group
ChronoArena SHALL validate GUID-referenced EnemyStats and EnemyImpact together using the player loader before publishing a local combat index.

#### Scenario: Review a valid file batch
- **WHEN** a developer previews a data.set-int batch for damage 37 and hitStopTicks 11
- **THEN** preview SHALL return both values and the candidate index digest without changing the source files or the active index
- **AND** applying that batch with the matching digest SHALL result in 63 HP and 11 ticks of hit stop on the next player's first hit

#### Scenario: Reject an incomplete or stale candidate
- **WHEN** either required entry is missing, a field is out of range, or the candidate digest differs from the reviewed digest
- **THEN** validation SHALL report the failure and preserve the last usable combat index
- **AND** a rejected file batch SHALL leave the original project assets and catalog unchanged on validation failure

#### Scenario: Retry after correcting the batch
- **WHEN** a developer corrects the batch and imports again
- **THEN** the incremental index and first-hit state hash SHALL match a normal build using an empty content directory
- **AND** the historical replay SHALL retain its baseline hash and trace

### Requirement: Independent player acceptance results
The local acceptance command SHALL report ownership checks and native compilation separately and SHALL fail if either fails.

#### Scenario: Successful emission with ownership errors
- **WHEN** the default native player builds but the strict check reports ownership errors
- **THEN** the report SHALL identify the diagnostic locations, preserve the failed strict result and exit nonzero
- **AND** a missing impact entry SHALL be tested against an isolated import followed by first-hit readback and a historical replay
- **AND** the replay SHALL NOT count as evidence of physical input, display latency or sustained 120 Hz

#### Scenario: Preserve live ownership contracts
- **WHEN** keyboard actions create their own bindings alongside explicitly shared bindings
- **THEN** the action-owned bindings SHALL be independent and later caller changes to a shared binding SHALL remain observable through the router

#### Scenario: Fixed tick counter boundaries
- **WHEN** frame time plus the existing remainder exceeds the signed 64-bit range
- **THEN** the stepper SHALL retain exact integer steps, dropped time and interpolation fraction when the resulting state fits
- **AND** an unrepresentable counter SHALL cause failure without mutating the previous state
