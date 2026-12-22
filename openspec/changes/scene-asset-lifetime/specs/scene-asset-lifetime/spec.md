## ADDED Requirements

### Requirement: Scene-owned WAL1 resources
The store SHALL acquire a resolved object once for all active slots and retire
it exactly once after its final owner leaves.

#### Scenario: Shared object and aliases
- **WHEN** two slots share a path and one slot names it twice through different IDs
- **THEN** the host loads it once, each slot owns one reference and unloading one keeps the other usable

#### Scenario: Re-entry
- **WHEN** an object is loaded after its last release
- **THEN** its new handle differs and the retired handle stays invalid

#### Scenario: Changed content
- **WHEN** a slot replaces an ID with a new digest while another slot still owns the old path
- **THEN** the replaced ID resolves to a different handle and the old handle remains usable until its final owner leaves

### Requirement: Atomic scene replacement
The store SHALL keep the current scene available until all requested objects are ready.

#### Scenario: Invalid selection
- **WHEN** the selection contains an unknown or repeated ID
- **THEN** the store rejects it before any host acquisition and preserves the old scene

#### Scenario: Failed preload
- **WHEN** the host rejects an object after a successful new acquisition
- **THEN** only successful new acquisitions are released in reverse order and the old scene can be used or retried

### Requirement: Native scene resource retirement
The OpenGL sample host SHALL defer object deletion until the final owner leaves and previous submissions complete on the owning context.

#### Scenario: Release while drawing
- **WHEN** a slot unloads inside an open texture batch
- **THEN** its private handles become invalid immediately, deletion waits for a closed batch and a completion barrier, and the surviving HUD still draws identical pixels

### Requirement: Bounded deferred retirement
An opt-in GL host SHALL use ordered zero-timeout completion tests, enforce both object and marker limits, and support explicit blocking cleanup.

#### Scenario: Delayed or failed marker
- **WHEN** a completion test times out or fails
- **THEN** the host retains that batch and subsequent objects, and only a confirmed prefix can be deleted without a blocking drain

#### Scenario: Saturation and shutdown
- **WHEN** all object reservations or marker slots are occupied
- **THEN** no live handle is overwritten, and a successful blocking drain disposes of every pending marker and retired object exactly once, including unsealed releases

#### Scenario: Re-enter before deletion
- **WHEN** the same path is acquired while its previous generation is pending
- **THEN** the older completion cannot delete the new generation
