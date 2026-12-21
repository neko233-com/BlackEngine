## Decision
Keep game logic, assets and frame production in Wang. The platform-only presentation ABI was emitted into the temporary host unit; that C++ emitter backend is retired and the host awaits wang-embed migration. Select the adapter at build time; do not ship a second API as a silent fallback. The Windows renderer receives immutable mesh handles, an array texture, a packed frame and optional per-instance data. A GPU adapter owns its resources, barriers, swap chain and synchronization. Replacement candidates must be prepared before releasing the previous generation.

## Ownership
tools/windows/emit-d3d12.ps1 owns DXGI and D3D12; emit-hlsl.ps1 and emit-wgl.ps1 own HLSL and the isolated OpenGL implementation; probe, verify and test-d3d12-player own acceptance. The shared emit-host, graphics strategy, launcher, build, comparison tests and documentation belong to the integration lane.

## Rollout
Use explicit opt-in with separate output paths for tests. No performance or default change until frame-time, lifecycle and field validation. Leave old binaries untouched on failed validation.
