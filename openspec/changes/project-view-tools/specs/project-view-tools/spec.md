## ADDED Requirements

### Requirement: View placements in BEUI1
The registration tool SHALL accept scene and game in the same positions as left and right and keep all existing command and membership constraints.

#### Scenario: Valid project controls
- **WHEN** a user explicitly registers view buttons and dropdowns
- **THEN** the emitted BEUI1 snapshot preserves row order and no child command runs

#### Scenario: Invalid project controls
- **WHEN** a zone has the wrong case or a duplicate ID spans two views
- **THEN** registration fails without replacing the prior snapshot
