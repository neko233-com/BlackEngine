## ADDED Requirements

### Requirement: Packaged native variant validation
The Android probe MUST be explicitly selected, restricted to disposable developer builds and absent from normal players. A migration MUST validate state and module outputs before replacing the live instance.

#### Scenario: Packaged migration and rejection
- **WHEN** a trusted alternate Wang module exists in the installed probe APK
- **THEN** migrate its session in the current process without replacing the game package
- **AND** a corrupted candidate leaves the running module and session intact

#### Scenario: Normal application
- **WHEN** creating an ordinary APK
- **THEN** do not include the second module, snapshot entrypoint or migration probe
