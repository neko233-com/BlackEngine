## ADDED Requirements

### Requirement: User-selected language
The native editor SHALL default to English independently of OS language and support an explicit, persistent Simplified Chinese preference without changing project data.

#### Scenario: User changes language
- **WHEN** the user switches language with an active draft
- **THEN** the workspace redraws in the selected language without applying or discarding the draft and uses the preference on next startup if stored

#### Scenario: Preference absent or invalid
- **WHEN** the preference is missing or not recognized
- **THEN** English controls appear and user-authored strings and log output remain unchanged

### Requirement: Graphite workspace
The native workspace SHALL use graphite surfaces and blue highlights while retaining action identifiers, search virtualization and trust confirmation.

#### Scenario: Search devices
- **WHEN** the device picker opens
- **THEN** the localized search hint and visible indexed rows are drawn with the workspace palette
