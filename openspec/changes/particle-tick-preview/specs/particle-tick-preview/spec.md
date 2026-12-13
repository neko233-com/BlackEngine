## ADDED Requirements

### Requirement: Local particle inspection
The Editor SHALL preview the same compiled Wang emitter as the game, without invoking gameplay or loading project scripts.

#### Scenario: Frame navigation
- **WHEN** the user seeks backward, steps or replays
- **THEN** equal ticks with equal inputs have equal VFX1 state and do not write files or change edit history

#### Scenario: Draft change
- **WHEN** a user changes a committed draft parameter
- **THEN** refresh the preview at the current tick with that draft and retain the saved revision until explicit save

### Requirement: Reproducible source
Editor packaging SHALL include the exact statically compiled emitter sources.

#### Scenario: Offline rebuild
- **WHEN** packaging the Editor
- **THEN** its staged sources reproduce the release executable without the user's game
