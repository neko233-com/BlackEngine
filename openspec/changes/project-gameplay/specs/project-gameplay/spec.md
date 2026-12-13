## ADDED Requirements

### Requirement: Project game builds

A project build SHALL compile the chosen project's Wang code, load its own local assets, draw at native drawable resolution and run the project's tick on user input. Native hosts MUST NOT use WebView, WASM or a VM.

#### Scenario: Collect a target

- **WHEN** the player moves right for 24 ticks from spawn and performs a pickup
- **THEN** the score changes from zero to one, the first target disappears and the player remains at its new location; restarting resets all three

#### Scenario: Author change

- **WHEN** a project changes its Wang target positions or simulation
- **THEN** rebuilding must reflect those changes without any host code edits or changes to upstream game repositories

### Requirement: Game presentation

The BE2 stream SHALL bind nodes to one of 16 optional transform slots and reject illegal actor codes and mixed triangles. The GPU SHALL apply game poses without a per-frame scene upload.

#### Scenario: Hot asset replacement

- **WHEN** a compatible scene replaces the current scene in play
- **THEN** the running simulation, score and already-collected items MUST persist while the new presentation takes effect

#### Scenario: Invalid replacement

- **WHEN** an actor exceeds slot 16 or the material remainder is not canonical
- **THEN** the installed player retains the previous good scene

### Requirement: Isolated live preview

Live preview SHALL use the project's own compiled code only on explicit project launch. A data-only session MUST NOT silently run the last game's executable. Preview builds are not distribution packages.

#### Scenario: After packaging a different game

- **WHEN** a developer launches a graph or scene without a player override
- **THEN** build an engine-only preview in the new session, independent of installed files or previous distribution output
- **AND** use a session-local cache while accepting data edits without a process restart
