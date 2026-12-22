## ADDED Requirements

### Requirement: Interactive water
The player SHALL render an anime water surface and propagate footfalls and pointer hits to visible waves and airborne droplets.

#### Scenario: Foot contact
- **WHEN** the user walks the rig across the surface
- **THEN** foot contacts create expanding waves at the contact positions

#### Scenario: Splash and garment
- **WHEN** a water click sends drops into a stocking collider
- **THEN** the fabric responds locally with descending beads and fading wet marks

#### Scenario: Character selection
- **WHEN** a character blocks the ray to water
- **THEN** the existing part dialogue takes precedence

### Requirement: Stylized skin
The player SHALL distinguish the face from body skin and use controlled cel shadow regions without glossy skin highlights.

#### Scenario: Portrait
- **WHEN** the camera approaches the face
- **THEN** eye detail and blush remain visible under the new palette

### Requirement: Repeated asset reads
The importer SHALL accelerate unchanged local model reads and reject invalid cached input.

#### Scenario: Reuse and recovery
- **WHEN** the same model is requested repeatedly
- **THEN** validated data is reused and a corrupt cache can be rebuilt from the source
