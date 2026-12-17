## Why
Mini-game packages must render through the host WebGPU device, not the previous WebGL path.
## What Changes
- **BREAKING** Replace the sprite backend for WeChat and Douyin. Require a usable GPU device and webgpu canvas. Do not silently downgrade.
## Capabilities
### New Capabilities
- `native-minigame-webgpu`: GPU contract and verifiable output.
### Modified Capabilities
None; supersedes the renderer in the in-progress minigame-runtime change.
## Impact
Runtime, exporter, inspection, desktop build UI and host tests. No Wang ABI changes.
