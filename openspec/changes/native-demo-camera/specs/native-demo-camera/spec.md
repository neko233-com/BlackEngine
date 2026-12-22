## ADDED Requirements
### Requirement: Native lock visibility
The native player SHALL retain the Demo3D gameplay state across camera-only visibility changes and show a readable lock and pickup HUD at both supported window aspects.

#### Scenario: Turn near a wall
- **WHEN** the pawn approaches a wall and turns through a quarter turn and a rapid reversal
- **THEN** the obstructing wall is lowered, restored when clear and lowered again on return
- **AND** the camera-facing marker and pawn are visible in native framebuffer samples

#### Scenario: Collect while locked
- **WHEN** a replay picks up a target in 1280×720 and 960×720 windows
- **THEN** the pickup count advances once, the next target is locked and the HUD anchors match their scaled positions

#### Scenario: High-density native window
- **WHEN** the same trajectory runs with a 3840×2160 drawable
- **THEN** the native player uses the requested drawable dimensions and the heading uses high-density glyphs
- **AND** the projected character and lock remain visible with the obstruction removed

#### Scenario: Coplanar floor highlight
- **WHEN** a planar tile straddles a toon highlight threshold in the reference view
- **THEN** both halves share a view sample while retaining their own normals and depth
