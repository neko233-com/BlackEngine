## ADDED Requirements

### Requirement: Independent GUI package
The editor SHALL consume the external `wang-gui` Git package by release tag and locked commit without maintaining a local implementation or relying on a sibling development checkout.

#### Scenario: Build with a locked package
- **WHEN** the declared Git revision is installed
- **THEN** the editor verifies the checkout locally and reads its GUI sources, `fonts/private` assets and packaging inputs from that revision

#### Scenario: Prepare the dependency
- **WHEN** an operator runs `pwsh -NoProfile -File tools/prepare-gui.ps1` from the repository root with an empty cache
- **THEN** the prepared package matches the Git tag in `editor/wang.toml` and the commit in `editor/wang.lock`

#### Scenario: Missing package
- **WHEN** the locked checkout is unavailable or differs from the expected revision
- **THEN** local resolution fails explicitly without downloading a replacement or substituting a test fixture or another repository

#### Scenario: Cook game fonts independently
- **WHEN** the game font cooker generates a BEF1 font
- **THEN** it reads `assets/fonts` from the engine without requiring the editor GUI cache

#### Scenario: Offline replay
- **WHEN** a test stages a recording host
- **THEN** the isolated manifest points at the staged host and the normal Git binding remains unchanged
