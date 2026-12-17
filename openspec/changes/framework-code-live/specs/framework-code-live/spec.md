## ADDED Requirements

### Requirement: Explicit framework-aware code preview
Trusted previews SHALL use a consistent, bounded snapshot of the installed fw sources and project gameplay. They MUST NOT implicitly authorize a sibling checkout or change normal distribution loaders.

#### Scenario: Compatible framework edit
- **WHEN** a method in the installed copy changes without changing the data schema
- **THEN** the code digest changes, the layout remains compatible and a verified new generation can resume the existing game

#### Scenario: Invalid or incompatible edit
- **WHEN** package validation, source consistency, layout, compilation or state restore fails
- **THEN** no replacement of the current game occurs and subsequent corrected edits can be applied

#### Scenario: Project without the dependency
- **WHEN** the project does not declare fw
- **THEN** retain the original fingerprint and do not observe an unrelated vendor directory
