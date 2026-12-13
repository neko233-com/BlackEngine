## ADDED Requirements

### Requirement: WebGPU effects in gameplay projects
Web gameplay SHALL render the shared Wang VFX1 batch using WebGPU and exclude its optional renderer in builds without enabled effects.

#### Scenario: World and Canvas
- **WHEN** the same emitter is configured in a mesh or sprite game
- **THEN** its world pass observes scene depth and its Canvas pass uses screen pixels, with unchanged deterministic VFX1 hashes across spaces

#### Scenario: Optional module
- **WHEN** rebuilding an enabled output directory with effects disabled
- **THEN** remove the stale renderer and omit its gameplay exports

#### Scenario: Development profile
- **WHEN** the emitter configuration changes during a local gameplay reload
- **THEN** require a new development profile instead of swapping incompatible emitter settings
