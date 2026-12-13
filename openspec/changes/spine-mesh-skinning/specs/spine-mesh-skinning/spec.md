## ADDED Requirements
### Requirement: Bounded mesh attachments
The bounded loader SHALL validate mesh dimensions, normalized UV pairs, triangle topology and bone influences before returning a usable skeleton.
#### Scenario: Round trip
- **WHEN** a valid plain or weighted mesh is serialized and reloaded
- **THEN** UV, geometry, attachment and influence data survive
#### Scenario: Invalid packed data
- **WHEN** streams are truncated, indices invalid or weights invalid
- **THEN** return an error and no usable skeleton

### Requirement: Ordered sampled surfaces
The library SHALL preserve slot order and tint while recomputing world coordinates from the current pose.
#### Scenario: Weighted animation
- **WHEN** two bones move independently
- **THEN** points are weighted sums of their transformed local coordinates, without accumulation
#### Scenario: Failed binding
- **WHEN** a mesh is invalid or unbound
- **THEN** no stale or partial batch survives
