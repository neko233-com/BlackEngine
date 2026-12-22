## Context

The consumer needs a complete set of GPU handles, but never needs to retain every decoded plane on the CPU. The current eager API serves editors and tools that require independent images and remains available.

## Decisions

The opt-in path performs geometry and pose checks first. An explicit cursor checks asset identity, sampler count and the remaining pixel budget on every read. It must advance only after successful decoding. The headless consumer exhausts it. The GPU consumer copies each plane before advancing, restores unpack state and deletes any in-progress handles on error. Uniforms and mesh creation still use the existing renderer. A single upload scratch allocation is reused per resource class. Peak decoded bytes, process peak RSS, transfer bytes and GPU allocations are separate quantities.

## Risks / Trade-offs

Lifetime shortening alone might not reduce allocator high water marks. Compare whole-process measurements before selecting the default. Skipping PNG checks or replacing corrupt slots by white samples is prohibited. The no-texture neutral sampler remains valid. Last-reference CPU detachment and GL deletion do not measure physical memory returned.
