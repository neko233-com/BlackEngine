## ADDED Requirements

### Requirement: Sprite gameplay projects

Editor SHALL distinguish official demo2d GPU projects from demo3d gameplay and legacy software demos.

#### Scenario: Inspect

- **WHEN** a demo2d gameplay project opens
- **THEN** a read-only atlas view identifies tile indices, the tooling scene is explicitly non-rendering, and no project code executes

#### Scenario: Launch and replace atlas

- **WHEN** the user starts Play or Live and the selected atlas changes during Live
- **THEN** use the trusted project commands, observe a real native window and preserve the running Live process across the new commit
