## ADDED Requirements

### Requirement: Independent project views

The engine MUST support independent project views.

#### Scenario: Nested navigation
- **WHEN** a developer selects a nested group from a detached view
- **THEN** the editor MUST reveal its ancestors without changing folds in the docked view

#### Scenario: Window ownership
- **WHEN** a developer opens an existing tool again or docks it
- **THEN** the manager MUST reuse the existing handle on open and release it on dock

#### Scenario: Responsive span
- **WHEN** a span exceeds the available column count
- **THEN** the layout MUST clamp the span to the grid and report the resolved position
