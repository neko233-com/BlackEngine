## ADDED Requirements

### Requirement: Optional native dependency download
The engine SHALL support the Wang native downloader without a system Git installation and require equivalent repository identity and content across mirrors.

#### Scenario: No Git available
- **WHEN** the user selects a pinned public dependency using the included native provider
- **THEN** the engine checks its source snapshot and exposes the resulting path for offline consumption

#### Scenario: Mirror gives a different version
- **WHEN** the result does not match the requested pin
- **THEN** the operation fails before replacing or executing content
