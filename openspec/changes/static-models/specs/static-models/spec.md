## ADDED Requirements

### Requirement: Static geometry from GLB

Authors SHALL reference local binary glTF 2.0 meshes by relative path and mesh index without embedding vertices in source code. Tools MUST validate input before publishing.

#### Scenario: Indexed and unindexed triangles

- **WHEN** valid mesh data is referenced along with primitives and behavior
- **THEN** preserve positions under the node transform, apply inverse-transpose to normals, supply face normals when absent, honor binding flags and enforce the combined BE2 budget

#### Scenario: Bad model

- **WHEN** a referenced path escapes, a buffer is external, an index or span is invalid, compression or skinning is required, or the source is interrupted
- **THEN** reject without clobbering the last valid output or preview

### Requirement: Pre-cooked player scenes

A player built with a model SHALL consume the cooked BE2 directly from the package, with the same GPU stream format and signed-update checks as a live scene.

#### Scenario: Offline and online

- **WHEN** starting an installed model project offline
- **THEN** render the packaged vertices with no web payload on native targets, and accept later valid updates without losing matching behavior state

#### Scenario: Changed dependency

- **WHEN** a model is edited without a scene JSON change
- **THEN** invalidate dependent scene recipes, reuse unaffected payloads, update the live preview without restart and retain the last generation on invalid edits

### Requirement: Standalone model examples

Template creation SHALL allow a models scene preset without changing demo gameplay or requiring the original asset directory at run time.

#### Scenario: Edit a local copy

- **WHEN** creating a template with ScenePreset models
- **THEN** both GLBs, their behavior scenes and the resource graph MUST live under the new project and independently cook to the same geometry as the official example

### Requirement: Native editor depth pass

The editor SHALL use the pure Wang GUI mesh pass for static geometry and retain readable 2D controls after the pass.

#### Scenario: Occluded triangles and foreground controls

- **WHEN** the native sample draws a near indexed triangle before an overlapping far triangle, then a 2D overlay
- **THEN** the GPU readback MUST show the near surface in the overlap and the overlay in front of it
