## ADDED Requirements

### Requirement: Explicit opt-in and bounded bake

The automatic GI module SHALL be disabled by default and SHALL reject invalid configuration or oversized input before publishing a volume.

#### Scenario: Default configuration is disabled

- **WHEN** a caller uses `AutoGiConfigDefault()`
- **THEN** `enabled` is false and baking refuses with an explicit error

#### Scenario: Budget is exhausted

- **WHEN** the requested probe spacing produces more probes than `max_probes`
- **THEN** spacing is coarsened until the grid fits, `degraded` is true and the probe count stays bounded

#### Scenario: Invalid input

- **WHEN** spacing, bounce count, probe budget or triangle budget is invalid
- **THEN** baking fails explicitly without returning a usable volume

### Requirement: Automatic scene lighting

The bake SHALL derive bounds, occlusion, albedo and probes from visible scene meshes and the scene directional light without authored probe boxes.

#### Scenario: Direct light and shadow mask

- **WHEN** a visible cube blocks the sun from a probe
- **THEN** the probe's direct sun contribution is removed while ambient/sky remains

#### Scenario: Colored diffuse bounce

- **WHEN** a green floor receives direct light and `bounces` is positive
- **THEN** nearby visible probes receive a green-biased bounce contribution

### Requirement: Deterministic day/night sampling and optional reflections

Sampling SHALL be deterministic, bounded and reject invalid queries.

#### Scenario: Day/night blend

- **WHEN** the same point is sampled with time-of-day 0 and 1
- **THEN** the night result differs and matches the baked night sky/sun scenario

#### Scenario: Invalid query

- **WHEN** the query is out of bounds, has a zero normal or no visible probe corner
- **THEN** sampling returns `-1` explicitly

#### Scenario: Reflections are opt-in

- **WHEN** `reflections` is false
- **THEN** `AutoGiReflection` returns `-1` and `AutoGiReflectionCubemap` returns an empty list; when true they return directional colours within the baked bounds

#### Scenario: Shadow mask factor

- **WHEN** the direct sun is blocked at a surface point and `shadow_mask` is true
- **THEN** `AutoGiShadowFactor` returns 0; open sky returns 255 and disabled shadow mask returns 255; invalid query returns -1

### Requirement: Automatic lightmap atlas

The module SHALL optionally unfold visible scene triangles, pack bounded charts into a day/night atlas, dilate borders and reject atlas overflow.

#### Scenario: Auto lightmap bake

- **WHEN** `lightmap` is enabled with a valid atlas size and texel size
- **THEN** one chart is produced per visible triangle, the atlas contains non-zero day/night pixels and `AutoGiLightmapSample` returns colours for covered points

#### Scenario: Atlas too small

- **WHEN** a chart or packed atlas does not fit the configured size
- **THEN** baking fails explicitly with a lightmap error instead of truncating

### Requirement: Opt-in renderer, Player and editor consumption

The engine SHALL consume AutoGi only when explicitly enabled and SHALL keep default frames unchanged when disabled.

#### Scenario: Renderer consumes volume and lightmap

- **WHEN** `RenderSceneGi` is called with an enabled valid volume
- **THEN** it draws with GI/lightmap/shadow/reflection shading and produces a different image hash than the default `RenderScene`; day and night time values differ

#### Scenario: Invalid volume is refused

- **WHEN** `RenderSceneGi` receives a disabled or invalid volume
- **THEN** it returns false before writing to the target image

#### Scenario: Player and editor opt-in

- **WHEN** `PlayerEnableGi` or `EditorEnableGi` succeeds and frames are drawn/rendered
- **THEN** image hashes differ from the default frame; changing time-of-day changes the result; disabling restores the default Player frame hash and default editor path

#### Scenario: Default paths unchanged

- **WHEN** GI is not enabled
- **THEN** `RenderScene`, `PlayerDraw` and `EditorRender` keep their previous output and frame hashes
