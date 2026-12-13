## ADDED Requirements

### Requirement: Gameplay projects

The editor SHALL allow guarded actor edits without invoking project code on open or mistaking the static pose for interactive gameplay.

#### Scenario: Edit a binding

- **WHEN** a selected node changes slot
- **THEN** only the integer binding changes, other tokens survive, invalid input cannot write and preview offsets stay out of source

#### Scenario: Launch

- **WHEN** a saved gameplay project opens Play or Live
- **THEN** pass the project to the engine, launch a native window, distinguish offline software replay and let Stop close the launched process tree
