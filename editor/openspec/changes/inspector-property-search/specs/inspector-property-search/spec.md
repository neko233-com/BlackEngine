## Purpose
Find controls on a selected scene object while preserving the active document.

## ADDED Requirements

### Requirement: Filter selected GameObject properties
The scene Inspector SHALL filter component and property labels as the user types, supporting Chinese and case-insensitive English names independently of UI language.

#### Scenario: Find a folded property
- **WHEN** the user searches for Scale or 缩放 on a selected object with Transform collapsed
- **THEN** show the scale row inside Transform, hide unrelated rows, and restore the prior folds on clear

#### Scenario: Focus and navigation
- **WHEN** the user types in Inspector search and presses Enter
- **THEN** focus the first matching editable field, traverse only matching visible fields with Tab or Shift+Tab, and preserve normal validation and undo

#### Scenario: No results
- **WHEN** the query has no matches
- **THEN** show an empty state without changing selection or history; search input MUST NOT activate scene tools, delete objects, or launch the project

#### Scenario: Other panes
- **WHEN** the user switches to a different Inspector type or searches the Project or Hierarchy
- **THEN** the object filter does not consume those inputs
