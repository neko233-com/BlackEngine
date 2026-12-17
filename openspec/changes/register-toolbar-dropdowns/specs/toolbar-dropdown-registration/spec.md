## ADDED Requirements

### Requirement: Register project-defined dropdowns
The engine SHALL accept single-level project dropdowns on the top, left or right toolbar and preserve command order, global ID uniqueness, the existing action allowlist for children and the 128-row limit including headers.

#### Scenario: Interleaved groups
- **WHEN** child rows refer to an earlier Dropdown by the exact zone group:<id>, including separate Run commands
- **THEN** publish them alongside ordinary five- and six-field rows in the emitted order without executing child commands

#### Scenario: Invalid grouping
- **WHEN** a header has no children, uses an unsupported or implicit zone, is nested, or a child references a missing, later or non-dropdown parent
- **THEN** reject the entire registration and preserve any previously published snapshot

#### Scenario: Global limits
- **WHEN** any header or child repeats an ID, contains an unsupported action or causes the total to exceed 128 rows
- **THEN** reject the registration without replacing the old toolbar
