## Context
First platform canvas, local game code and assets; platform JS GPU access is not assumed.
## Goals / Non-Goals
WeChat auto selects WebGPU then WebGL2. Douyin requires WebGPU. A browser or a WebGPU implementation backed internally by Metal cannot stand in for direct access to the native Metal API.
## Decisions
Use a device, WGSL pipeline, batched sprites and the same fitted rectangle for touch. Stage validated RGBA8 for hosts with filesystem access and PNG for image-only hosts. Keep gameplay separate from the graphics API.
## Risks / Trade-offs
More package bytes, enforce existing 4 MiB limit. Distinguish simulated host, hardware readback, developer tools and real devices in all reports.
## Ownership
Renderer, lifecycle tests and GPU replay have independent owners. Integration owns exporter, runtime, editor settings and docs.
