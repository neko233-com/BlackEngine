## ADDED Requirements
### Requirement: Local framework Code Live acknowledgements
The editor SHALL use the existing per-session consent flow and expose actual watcher acknowledgements for a trusted project with an installed local framework.

#### Scenario: Compatible edit, refusal and recovery
- **WHEN** a creator explicitly confirms Code Live, changes an installed framework method, attempts a layout change, then restores the compatible implementation
- **THEN** the console records successful activation, failed compilation and a later activation in the same owned player, and Stop closes that player

#### Scenario: No trust
- **WHEN** the project is opened or the trust prompt cancelled
- **THEN** there is no watcher and no built-in project source rewrite
