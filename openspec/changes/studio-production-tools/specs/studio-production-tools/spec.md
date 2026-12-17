## ADDED Requirements

### Requirement: Independent role planning
The system SHALL open and export a local production plan without loading a game or a rendering backend.

#### Scenario: Handoff
- **WHEN** an art, audio, design or engineering lead exports a role sheet
- **THEN** only that role's work and its handoff fields appear in Markdown or static HTML
- **AND** a disabled backend stays visibly disabled without losing its records

### Requirement: Concurrent work
The system SHALL apply each native command batch against a single expected revision.

#### Scenario: Two different agents start from one snapshot
- **WHEN** both submit different edits with the same expected revision
- **THEN** at most one wins and the other can re-read the board before retrying
- **AND** a failed operation cannot leave a partial edit on disk

### Requirement: Direction changes
The system SHALL preserve prior decisions and identify dependencies affected by a change.

#### Scenario: Changing from 2D to 3D and cutting a feature
- **WHEN** the planner records two named decisions and marks work for review, rework or removal
- **THEN** both decisions remain visible in order, the affected work retains its delivery references and the report identifies downstream work

### Requirement: Resource accounting
The system SHALL distinguish scheduling dependencies from per-resource production and consumption cycles.

#### Scenario: A detached loop balances numerically
- **WHEN** transfers sum to zero inside a closed group with no source or sink
- **THEN** the audit still reports missing reachability in both directions

### Requirement: Internal production data
The toolchain SHALL keep production records and asset tags out of player and hot update inputs.

#### Scenario: A production ledger is copied under a different filename
- **WHEN** a player entry references the renamed ledger with its format marker intact
- **THEN** the export fails without publishing that file

### Requirement: Play while downloading
The Web runtime SHALL preserve the active version during verified group prefetch.

#### Scenario: A pending download is cancelled
- **WHEN** the user cancels before activation
- **THEN** the current content remains readable and the cancelled candidate is not activated

### Requirement: Cinematic playback measurements
The renderer SHALL allow absolute time sampling and report continuous frame timings for individual post effects.

#### Scenario: Repeatable camera sample
- **WHEN** the same camera track, scene, resolution and timestamp are sampled twice
- **THEN** their camera parameters and rendered hashes agree

### Requirement: Data-only agent interaction
The PM SHALL expose bounded data queries without loading HTML or invoking a browser.

#### Scenario: Polling an unchanged plan
- **WHEN** a caller provides the revision of a cached query
- **THEN** the response can indicate that the data is unchanged without returning task payloads

#### Scenario: Review before writing
- **WHEN** a web planner exports edits and an agent runs a native dry run
- **THEN** the native validator reports the proposed revision without saving
- **AND** committing the same operation against the same base produces the predicted revision

### Requirement: Task field selection
The PM CLI SHALL allow a read-only agent to select a subset of task columns while retaining the same revision, order, total and page boundaries.

#### Scenario: A coordinator checks the status of a team
- **WHEN** the agent queries tasks with `--fields id,status`
- **THEN** each row contains only the requested ID and status
- **AND** an invalid column list fails even with an unchanged revision

### Requirement: Projected game UI
The runtime SHALL support drawing an existing two-dimensional layout in a three-dimensional scene with consistent occlusion and pointer events.

#### Scenario: A foreground mesh covers a tilted panel
- **WHEN** a pointer lands on an occluded pixel
- **THEN** the hidden panel receives no click
- **AND** an unobstructed pixel over its button maps back to the local canvas coordinates

#### Scenario: Shared orthographic scene
- **WHEN** a host renders meshes, sprites and canvas planes with the same vertical extent
- **THEN** moving a parallel plane in depth keeps its projected size
- **AND** the same depth test decides visible and clickable canvas samples

#### Scenario: Input during a resolution change
- **WHEN** several pointers are pressed and the host changes the target or viewport
- **THEN** old press records cannot activate a new control
- **AND** subsequent input is mapped from the visible viewport using the new geometry

### Requirement: Inspectable canvas assets
The editor and headless tool SHALL render a bounded canvas document using the game's projection and picking logic without executing project code.

#### Scenario: Compare visual and data-only checks
- **WHEN** a creator requests a capture and an agent inspects the same source at the same resolution and pose
- **THEN** both results identify the same frame hash, pixel count, surface, target and local coordinates
- **AND** data-only inspection publishes no images or HTML

#### Scenario: A broken asset replaces a valid preview
- **WHEN** a user selects a canvas with a malformed hierarchy
- **THEN** the Inspector clears prior pixels and probes and reports a parse error without altering the source
