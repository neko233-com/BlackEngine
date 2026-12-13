## Why
The 2D playable template still upscales a CPU framebuffer. It needs a GPU path driven by actual project simulation.
## What Changes
Add an opt-in gameplay preset to demo2d, Wang sprite extraction, atlas updates and instanced rendering on all four players.
## Capabilities
### New Capabilities
- `sprite-gameplay`: Native project simulation and ordered sprite batches.
## Impact
Project staging, templates, GPU hosts, Editor and Hub. No Wang core dependencies on graphics.
