## ADDED Requirements
### Requirement: Mixed mesh preview
The Editor SHALL show sampled meshes and regions in slot order in both projections using the same sampled pose.
#### Scenario: Switching views
- **WHEN** a paused rig changes between World and Canvas
- **THEN** bone weights, atlas coordinates and clip time are retained while the projection changes
#### Scenario: Invalid reload
- **WHEN** the geometry cannot be loaded or sampled
- **THEN** show a diagnostic without drawing stale geometry
#### Scenario: Inspect weights
- **WHEN** wireframe is enabled on a mixed rig
- **THEN** show triangle edges and the selected bone's influence at the vertices without changing playback
#### Scenario: Installed sources
- **WHEN** packaging the Editor
- **THEN** include the matching Wang GPU and rig implementations for source rebuild
