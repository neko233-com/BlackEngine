## ADDED Requirements

### Requirement: Publish a bounded adaptive bake

The volume SHALL retain only a successful bake and report incomplete refinement explicitly.

#### Scenario: Probe budget is exhausted

- **WHEN** deeper subdivision would exceed the caller's limit
- **THEN** the parent remains available, the allocated count stays bounded and degradation is reported

#### Scenario: Content replacement fails

- **WHEN** an authored replacement fails validation or all its probes lie in solid geometry
- **THEN** the previous bake remains queryable

### Requirement: Sample two directional lighting scenarios

The sampler SHALL use world-space position, surface normal, trilinear weights and a continuous day-to-night factor.

#### Scenario: An opaque box separates two points

- **WHEN** a coarse cell includes lit probes on the other side of a wall
- **THEN** blocked probe segments are excluded and remaining corner weights are normalized

#### Scenario: Light reflects from a green floor

- **WHEN** a downward-facing surface receives light from an illuminated green diffuse patch
- **THEN** the result contains a green component and rejects an incident red-only light on that patch
