## ADDED Requirements

### Requirement: Compute culling drives an indirect draw

The WebGPU host SHALL run the WGSL cluster cull compute shader and render only the compacted indirect draw records it produces.

#### Scenario: Visible and culled clusters

- **WHEN** four clusters are visible, laterally outside, behind the camera and over the error limit, with limit 1000
- **THEN** the CPU reference, GPU count and visible id list agree on cluster 1, the draw record is `indexCount=6, instanceCount=1, firstInstance=0`, the visible quad is red and the culled positions remain black

### Requirement: Player integration is opt-in

The WebGPU player SHALL load and encode the VirtualGeometry pipeline only when the canvas has `data-virtual-geometry`, and SHALL draw into the same scene target before post-processing.

#### Scenario: Marker absent

- **WHEN** the canvas has no `data-virtual-geometry` attribute
- **THEN** no VirtualGeometry assets are loaded and the base player render path is unchanged

### Requirement: File-backed and async page loading validate failures

The streaming layer SHALL read encoded pages through `FileSource`, preserve resident state on missing files and load pages asynchronously with bounded concurrency and deterministic first-request order.

#### Scenario: Missing page file and delayed loaders

- **WHEN** a page file is missing or an async loader returns an empty payload
- **THEN** the streamer keeps prior resident pages and counters, while the async loader rejects and never exceeds the requested concurrency
