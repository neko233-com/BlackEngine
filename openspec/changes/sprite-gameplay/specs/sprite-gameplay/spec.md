## ADDED Requirements
### Requirement: Project-owned 2D gameplay
The demo2d gameplay preset MUST execute project Wang simulation and submit bounded ordered GPU instances at target resolution without upscaling a software framebuffer.
#### Scenario: Move and upgrade
- **WHEN** a gameplay project is played and receives movement or upgrade input
- **THEN** the real game state drives both world sprites and HUD
#### Scenario: Invalid instance list
- **WHEN** the project exceeds the batch contract or supplies invalid data
- **THEN** the bridge reports failure without publishing a partial batch
### Requirement: Atlas updates
The 2D player MUST validate atlas shape before activating base or replacement content.
#### Scenario: Replace during play
- **WHEN** a valid alternate atlas is activated
- **THEN** gameplay state persists and the next draw uses the new atlas
#### Scenario: Wrong size
- **WHEN** a replacement has incompatible dimensions
- **THEN** the active atlas stays usable
