## ADDED Requirements

### Requirement: Trusted Android A/B builds
An explicit development preview SHALL package two compatible AOT gameplay modules and a local switch, separately from distribution builds.

#### Scenario: Local project sources
- **WHEN** both projects have the same application, template and schema and different code including supported local framework edits
- **THEN** build a separately identified, offline, development-signed APK with both ABI slices for each module

#### Scenario: Scope guard
- **WHEN** a comparison uses mismatched layouts, external package references, release signing or remote updates
- **THEN** refuse the build and do not silently create a single-module package

### Requirement: User-directed live comparison
The user SHALL be able to switch between the packaged implementations on demand in the same foreground game.

#### Scenario: Successful switch
- **WHEN** a compatible candidate passes trial and state validation
- **THEN** keep the session, execute subsequent input with the selected module and allow a switch back

#### Scenario: Failed switch
- **WHEN** a candidate fails validation
- **THEN** retain the active gameplay and inform the user of the refusal
