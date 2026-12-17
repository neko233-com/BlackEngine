## ADDED Requirements

### Requirement: Project startup asset
A new project SHALL name assets/main.scene as its scene and bind this file to the default main package. A player build MUST include its cooked data. A build SHALL reject missing or redirected main input.

#### Scenario: Cook the scene
- **WHEN** a fresh template is built
- **THEN** the main mesh is derived from the project scene and no project Editor scripts are shipped

#### Scenario: Legacy project
- **WHEN** an old project has no scene field and still has its original assets/game.scene.json
- **THEN** editing and building it do not silently migrate its files

### Requirement: Regression reporting
Verification SHALL distinguish parameter cases from end-to-end runs.

#### Scenario: Parameter sweep
- **WHEN** the engine matrix runs
- **THEN** report the tested inputs and failure context without counting them as player installations
