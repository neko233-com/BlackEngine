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

### Requirement: Responsive containers
The stylesheet engine SHALL match named and anonymous size queries against an explicitly allocated widget region. Resolution SHALL keep the window's media bindings independent of container dimensions.

#### Scenario: Resize a docked panel
- **WHEN** a divider crosses a panel query boundary in a fixed window
- **THEN** the extension grid recalculates its track count and axis gaps from the panel rectangle
- **AND** its keyboard selection stays visible and a click sampled from the previous grid cannot activate a command

#### Scenario: Render dashboard cards
- **WHEN** the settings theme requests one or several equal tracks
- **THEN** the dashboard respects readable minimum widths, places cards inside the allocated area, and moves focus using the rendered rows

#### Scenario: Reject a broken query
- **WHEN** a project declares empty ranges, nested conditions, local root variables or an invalid repeat count
- **THEN** the current stylesheet remains applied and the project receives an actionable diagnostic

### Requirement: Interactive breakpoint inspection
The designer SHALL display the rendered dimensions of its own preview, support pointer and numeric sizing, and keep preview changes separate from document edits.

#### Scenario: Adjust a draft
- **WHEN** the creator drags an edge, types a size or reloads a theme with a pending property edit
- **THEN** the designer retains the active item, pending text and document history
- **AND** cancelling a drag restores the original size and releases pointer capture

### Requirement: Project panel acceptance
The CLI SHALL read the project's bounded panel manifest and optional styles in isolated 2D and 3D fixtures. Plan instructions SHALL NOT dispatch project actions or invoke project code.

#### Scenario: Measure two adjacent sizes
- **WHEN** a plan selects a page and records two designer widths on opposite sides of a query
- **THEN** the report includes each actual grid, a hit map, a full resolution frame and the input digests
- **AND** the source document remains unchanged

#### Scenario: Invalid definition
- **WHEN** the manifest or stylesheet is invalid
- **THEN** the run fails with the affected step and frame, even if a fallback grid could satisfy a numeric assertion
