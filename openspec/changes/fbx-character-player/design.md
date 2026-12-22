## Context

The local stage retains FBX sources and converted TGA textures. Character playback consumes that stage without invoking the source editor, its scripts or its shaders.

## Goals / Non-Goals

Keep deformation on the GPU, share the existing orbit game state and exercise actual framebuffer output. This slice targets one model and two clips in the macOS OpenGL player. Arbitrary FBX versions, layer stacks, Unity prefab interpretation, blend shapes and full material translation are outside its scope.

## Decisions

- Identify meshes by 64-bit geometry ID and original control point, allowing UV seams and material partitions without losing skin weights.
- Limit the palette per draw. Bind rigid parts to the owning node, retain four normalized joint influences elsewhere, and sample baked local TRS curves before composing the hierarchy. Mix compatible takes using local channels and short Euler arcs.
- Use the same input and fixed gameplay step in OrbitPlayer. Draw after the court and before post-processing. Bind generated textures by checked report entries. Keep graphics procedures and vertex storage with the current renderer.
- Separate bounded input and framebuffer readback from interactive code. Compare poses at the same world state. Collect CPU wall intervals only after warmup.

## Risks / Trade-offs

A staged source must be locally available. Graphics backend support, stable high refresh rates and physical latency require separate verification. A compatibility-profile shader and a planar shadow cover this scene only.
