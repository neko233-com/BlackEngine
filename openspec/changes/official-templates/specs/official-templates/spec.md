## ADDED Requirements

### Requirement: Official project templates

BlackEngine SHALL reference Demo2D and Demo3D as independent first-level submodules and create editable standalone copies pinned to their revisions without changing the checkouts.

#### Scenario: Create an independent project

- **WHEN** a developer or agent creates a new project from either template
- **THEN** include its real Wang sources and tests but no Git metadata, engine checkout or old outputs; reject existing destinations, untrusted paths or incomplete templates

### Requirement: Desktop project tools

Hub SHALL discover the official templates, create projects and reopen existing projects in Editor. Editor MUST preserve human-readable files, expose selection and editing to agents, and reject conflicting saves.

#### Scenario: Modify and play

- **WHEN** a developer edits the game settings and requests Play
- **THEN** build and launch the native playable game using those settings, and surface build errors without substituting a screenshot or browser
- **AND** distinguish editing the supplemental engine scene from editing demo game code

#### Scenario: Agent and human collaboration

- **WHEN** a file is modified externally during an edit
- **THEN** do not silently discard either change; provide a visible conflict and a targeted revision-guarded edit path
