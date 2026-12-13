## ADDED Requirements

### Requirement: Declarative groups
Projects SHALL be able to register ordered bilingual commands in an optional toolbar dropdown without editing the Editor or player sources.

#### Scenario: Grouping tools
- **WHEN** the author declares a parent followed by multiple children
- **THEN** only the parent occupies toolbar space and Tools and global search also list each child by group and label

#### Scenario: Invalid membership
- **WHEN** a snapshot declares nested, forward, empty or duplicate groups
- **THEN** refuse the invalid snapshot and never dispatch a command through that invalid revision

### Requirement: Native command selection
Opening a project dropdown SHALL not run project code and SHALL support search, virtualized rows, scrolling, keyboard selection and cancellation.

#### Scenario: Choosing a handler
- **WHEN** the user selects a Run child by mouse or keyboard
- **THEN** require an explicit one-time confirmation of its fixed project command path before execution

#### Scenario: Catalog changed
- **WHEN** an open or pending selection no longer belongs to the current toolbar snapshot
- **THEN** discard the stale selection and require a new user action

#### Scenario: Pointer and keyboard
- **WHEN** the user moves the pointer over a visible filtered row and then navigates by keyboard
- **THEN** highlight the hovered item, but do not return to the pointer on a subsequent idle frame

### Requirement: Optional project starter
The Editor MSI SHALL provide a separate, digest-indexed copy of the toolbar example, never activated by installation.

#### Scenario: Inspect the packaged example
- **WHEN** the installer is unpacked
- **THEN** Sources/BlackEngine-Editor/examples/Editor contains wang.toml, toolbar.wang, toolbar_api.wang and Commands/report.wang without any generated toolbar snapshot or automatic deployment to a project
