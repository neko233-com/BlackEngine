## ADDED Requirements

### Requirement: Material bindings

The player SHALL support independent planar texture layers, animation and tint on authored scene nodes. It MUST use one resident texture array, one draw for all opaque triangles and the same material encoding on all targets.

#### Scenario: Two surfaces

- **WHEN** a rotating cube and a stationary pyramid use distinct layers
- **THEN** both sample their own texture and an unbound node remains untextured; changing only the second layer affects only its users

#### Scenario: Dirty dependency

- **WHEN** a palette or PNG referenced by an array changes
- **THEN** invalidate the affected cooked set even if the descriptor did not change and reuse unrelated scene and audio data

#### Scenario: Live nested edit

- **WHEN** a layer's palette becomes invalid, is repaired with new pixels and is then restored without touching its graph or array descriptor
- **THEN** the running preview MUST retain the old generation during the error, display the repair, and recover the original GPU image without restarting

### Requirement: Atomic set replacement

A new BE4 generation MUST check layer compatibility before commit and not expose half-updated resources.

#### Scenario: Missing layer

- **WHEN** a valid signed scene refers to a layer not present in the candidate texture
- **THEN** reject the generation, keep the last good display and restore it offline

#### Scenario: Invalid input

- **WHEN** bindings vary within one triangle or an array has illegal dimensions, count, pixel length or exceeds the shared byte limit
- **THEN** reject before drawing the asset
