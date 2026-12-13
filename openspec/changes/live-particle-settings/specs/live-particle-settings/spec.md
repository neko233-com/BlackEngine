## ADDED Requirements
### Requirement: Authenticated particle data
Project catalogs SHALL include a BPK4 header only for an explicit validated particle asset under the project signature domain.

#### Scenario: Canonical header
- **WHEN** a project publishes a particle asset
- **THEN** append enabled, canvas, seed, count, life, interval, x, y, z and RGB24 as canonical decimal integers to the rollout, group and speed, without changing unrelated resource chunks

#### Scenario: Invalid data
- **WHEN** a header is unscoped, noncanonical, out of bounds, requests sprite world space or enables stripped code
- **THEN** reject it without changing the last good state

### Requirement: Transactional presentation replacement
Players SHALL keep gameplay state and commit validated settings at a frame boundary.

#### Scenario: Partial update
- **WHEN** only speed or another resource changes
- **THEN** preserve the active particle clock and sequence

#### Scenario: Effect change
- **WHEN** effective settings change or revert to the baked settings via a legacy catalog
- **THEN** start the new effect at tick zero or stop drawing if disabled, retaining the last consumed sprite frame
