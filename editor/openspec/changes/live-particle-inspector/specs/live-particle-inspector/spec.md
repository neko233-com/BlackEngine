## ADDED Requirements
### Requirement: Edit during an authorized session
The editor SHALL allow particle authoring during explicit Live without relaunching the project, while retaining existing conflict checks and blocking incompatible tasks.

#### Scenario: Save draft in a running session
- **WHEN** the user changes emitter settings in a Live session built with particles and saves
- **THEN** keep the session and report the last published version independently of the local save

#### Scenario: Incomplete output
- **WHEN** a committed line is truncated or malformed
- **THEN** never infer a newer publication or particle mode

#### Scenario: Compiled without emitter
- **WHEN** Live reports that the player lacks the particle module
- **THEN** advise relaunch for enablement without implicitly running code
