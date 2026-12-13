## ADDED Requirements

### Requirement: Named asset graph

The engine SHALL publish deterministic, content-addressed dependency graphs from readable stable IDs. It MUST reject ambiguous inputs, cycles and paths outside the project, and avoid re-cooking unchanged inputs.

#### Scenario: Incremental edits

- **WHEN** two scenes share a texture and an author edits one scene
- **THEN** reuse the unaffected cooked inputs and shared chunks; invalid edits MUST leave the old signed index usable

#### Scenario: First run from a graph

- **WHEN** the build command is given a graph and optional selector
- **THEN** the corresponding scene, tint for entity ID 1, texture and optional bank MUST be embedded without adding a remote dependency or modifying the authoring sources

#### Scenario: Impact inspection

- **WHEN** a maintainer queries an ID without invoking an importer
- **THEN** list only its transitive package users in stable order and distinguish complete selectable roots from partial dependencies

### Requirement: Selective atomic updates

Every BE4 host SHALL validate BPK2 as defined in design.md before fetching any payload. Validate all graph rows, select a complete root and commit only the verified dependency closure.

#### Scenario: Shared package and optional sound

- **WHEN** a silent variant is selected instead of the signed default containing audio
- **THEN** no audio-only chunks are fetched, the complete selected generation survives offline restart, and an unavailable variant is rejected

#### Scenario: Corruption or ambiguous graph

- **WHEN** a signed catalog contains an invalid node, conflicting dependency, missing reference or invalid header, or a selected chunk is corrupt
- **THEN** preserve the previous live generation and accepted version

#### Scenario: Upgrade

- **WHEN** a newer eligible signed default selects a different complete package
- **THEN** prepare and activate that package as one generation without reinstalling or mixing dependencies

### Requirement: Atomic authoring preview

Local graph preview MUST NOT use the installed profile, a remote origin or a long-lived signing key. It SHALL track nested source edits including referenced WAV files and suppress unchanged releases.

#### Scenario: Interrupted edit

- **WHEN** the author writes invalid JSON then replaces it with a valid multi-asset edit
- **THEN** the same running player keeps the old frame until a full new generation is installed, without restarting
