## ADDED Requirements

### Requirement: Optional playable damage project
The generator SHALL publish only a complete new game from the reviewed Demo2D revision and SHALL leave existing projects, demos and engine templates unchanged.
#### Scenario: Create
- **WHEN** given an unused path
- **THEN** the project contains a hero-bound damage prefab, editable Wang component, binding, simulation, GPU adapter and tests
#### Scenario: Occupied destination or unreviewed simulation
- **WHEN** creation would overwrite data or the source digests do not match
- **THEN** reject creation before publishing any project

### Requirement: Per-session damage text
The GPU project SHALL feed actual combat damage to a bounded per-session pool, update it by simulation ticks, and emit whole numbers in the existing sprite batch.
#### Scenario: Hit during a multi-step update
- **WHEN** a projectile or orbit hit occurs before the final step
- **THEN** the hit is retained at its target position, with a lifetime reduced by subsequent steps only
#### Scenario: Repeated drawing and reset
- **WHEN** the scene is redrawn without stepping or a new session is started
- **THEN** redraw does not age active numbers, and reset or independent sessions do not inherit earlier numbers
#### Scenario: Capacity
- **WHEN** the pool or the draw budget is exhausted
- **THEN** recycle oldest entries and skip numbers that cannot fit without taking the HUD reserve
#### Scenario: Target at the top edge
- **WHEN** the first kill in the default 960×540 idle replay would position the value under the timer
- **THEN** the full glyph rises below the target, remains clear of the HUD and fades with simulation time
