## Context
Simulation remains in Wang. Assets and render ABI are staged into the private build directory. Do not migrate or rewrite user assets.

## Goals / Non-Goals
Enable one periodic emitter through assets/particles.json. Maintain the same game clock across different rendering backends. Other platforms, material graphs and network replication of arbitrary particle events are out of scope.

## Decisions
- Compile validated values into a separate Wang effect instance. Exclude the simulation, GPU pass and shader assets when absent or disabled.
- Project world quads with the gameplay camera; sort by depth and preserve ties. Canvas ignores the camera. Use straight alpha, no depth writes and per-device instance buffers.
- Keep the emitter outside game saves. Reset on restart. Reuse the current frame on resize, pause and device recovery.

## Risks / Trade-offs
Keep a fixed pool of 4096. One emitter doesn't replace a general particle authoring graph. Validate camera clipping and state leakage on hardware.
