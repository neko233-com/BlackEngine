## ADDED Requirements
### Requirement: Native gamepad mapping
Project Settings SHALL offer gameplay projects a bilingual gamepad editor for the exact 18 physical controls and seven combinable gameplay actions.
#### Scenario: Change an alias
- **WHEN** the user unbinds South and maps East to 64 and RT to 18
- **THEN** those masks are saved on explicit request, missing keys use engine defaults, and no action can bind the reserved reset bit
#### Scenario: Defaults
- **WHEN** a new project has no mapping
- **THEN** viewing the defaults does not create a file
### Requirement: Separate settings transaction
Controller edits SHALL have independent undo, redo, reset and save without affecting player settings or scene revisions.
#### Scenario: External edits
- **WHEN** a file has changed externally, is not regular or violates the schema
- **THEN** save cannot overwrite it, and reload is explicit
#### Scenario: Uncommitted input
- **WHEN** a draft is dirty and a user attempts to exit or switch pages
- **THEN** the draft is not silently lost or used as if saved
### Requirement: Player integration
The saved file SHALL be accepted by the existing project build pipeline.
#### Scenario: Host masks
- **WHEN** the edited project is rebuilt
- **THEN** exported targets receive the edited effective bindings without requiring a project script or a custom engine extension
