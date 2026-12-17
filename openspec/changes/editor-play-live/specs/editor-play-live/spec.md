## ADDED Requirements

### Requirement: Trusted single player launch
Windows Live SHALL restrict EditorPlay to launching a new project code watcher and report the hidden player PID independently.

#### Scenario: Trusted project
- **WHEN** the Editor launches a trusted project with Launch, WatchCode and EditorPlay
- **THEN** the requested Windows backend builds a private dockable P1 player with pause, stepping, performance and local code and resource polling, and emits editor-play-pid followed by an equals sign and decimal PID

#### Scenario: Incompatible options
- **WHEN** EditorPlay is requested without a project code watcher or with a supplied player
- **THEN** the request fails before launching a player

### Requirement: Isolated live account
The host SHALL retain the user's P1 save slot and lock while consuming only this session's asset cache.

#### Scenario: Save after reload
- **WHEN** an accepted local gameplay generation owns the game at normal shutdown
- **THEN** the owning module snapshots the session with its exact staged source fingerprint, compatible with an ordinary P1 player built from that source

#### Scenario: Incompatible save
- **WHEN** a locked, damaged or mismatched P1 save is encountered
- **THEN** startup fails without replacing that save
