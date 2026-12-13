## ADDED Requirements

### Requirement: Native particle asset parity
Native Android and iOS gameplay builds SHALL use the same strict blackengine.particles/1 asset as Windows and emit only an enabled configuration.

#### Scenario: Missing or disabled asset
- **WHEN** a gameplay project does not enable particles
- **THEN** no emitter or active particle shader is linked into its native renderer

#### Scenario: Unsupported sprite space
- **WHEN** a 2D project requests world-space particles
- **THEN** reject the build without rewriting project settings

### Requirement: Tick and rendering parity
Mobile hosts SHALL draw the same Wang instances without consuming ticks on redraws.

#### Scenario: Paused sprites
- **WHEN** gameplay stalls for an upgrade or death
- **THEN** advance particles only by the new simulation frames actually consumed

#### Scenario: World and Canvas
- **WHEN** presenting a batch
- **THEN** test world instances against scene depth without depth writes, while Canvas uses pixel scale relative to the screen center without scene depth

#### Scenario: Restart and replay
- **WHEN** input restarts the game then replays the same fixed steps
- **THEN** reset the emitter and reproduce the same VFX1 ticks, hashes and same-device frames
