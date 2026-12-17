## Why
WeChat hosts vary in GPU availability. A native canvas path must preserve input and rendering across the supported graphics APIs.
## What Changes
- **BREAKING** Replace the sprite backend for WeChat and Douyin. Allow an explicit WebGL2 fallback for WeChat and keep Douyin on WebGPU. Record backend selection.
## Capabilities
### New Capabilities
- `native-minigame-webgpu`: GPU contract and verifiable output.
### Modified Capabilities
None; supersedes the renderer in the in-progress minigame-runtime change.
## Impact
Runtime, exporter, inspection, desktop build UI and host tests. No Wang ABI changes.
