## ADDED Requirements

### Requirement: Transport and contextual shortcuts
The Editor SHALL route viewport and transport shortcuts without consuming text-field input and without running a project automatically.

#### Scenario: Play
- **WHEN** an author starts native embedded play
- **THEN** keep the player in Game and allow pause, step and stop

#### Scenario: Focus
- **WHEN** a scene author uses a transform shortcut
- **THEN** the selected tool is available in Scene without modifying the document until an edit

### Requirement: Private fonts
The application SHALL use its packaged font families for its own content.

#### Scenario: Family collision
- **WHEN** a system font shares the upstream name
- **THEN** use the private family instead of requesting the upstream name
