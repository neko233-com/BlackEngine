## ADDED Requirements

### Requirement: Container scoped widget rules
The editor SHALL match a single parent and a widget, support four independent corner lengths and preserve hit geometry when only painting changes.

#### Scenario: Target a single toolbar
- **WHEN** a project scopes a rule to a tool ID under the left toolbar
- **THEN** controls outside that toolbar keep their own computed style

#### Scenario: Corners exceed the available size
- **WHEN** a pair of adjacent corners exceeds its edge
- **THEN** all four radii shrink proportionally and the resulting spans stay inside the rectangle

### Requirement: Independent revisions
The editor SHALL track observed and applied revisions separately for the workbench and dashboard.

#### Scenario: Incorrect dashboard edit
- **WHEN** a valid workbench change accompanies an invalid dashboard file
- **THEN** the workbench updates, the dashboard keeps its active revision and diagnostics identify the error

#### Scenario: Extension spacing changes during keyboard navigation
- **WHEN** a style update changes extension spacing
- **THEN** the active control remains visible and old hit IDs no longer dispatch

### Requirement: Reproducible theme review
The CLI SHALL read bounded project CSS into isolated fixtures and expose per-template evidence without executing project actions.

#### Scenario: Style validation fails
- **WHEN** a valid sized stylesheet fails parsing
- **THEN** the report identifies the failed stylesheet and preserves the recorded frame and hit map
