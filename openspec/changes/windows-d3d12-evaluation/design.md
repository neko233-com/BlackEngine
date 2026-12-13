## Decision
Separate API identity from feature level and from each supported operation. Keep automatic packaging on the installed WGL path. An additional version of Direct3D needs its own implementation and positive capability tests, not an alias. Keep Windows ABI imports isolated from other targets.

## Ownership
tools/d3d12/probe.* owns hardware ABI and test triangle. src/graphics/clip_stream.wang and tests/clip_stream.test.wang own camera projection and clipping. tools/windows, tools/player.ps1 and tools/d3d12/scene.* own dispatch, frame entry and verification. A readback is not a locally installed Player.

## Release decision
Require equivalent camera, shaders, textures, sprites, hot replacement and presentation, device-loss/resize tests, and measured frame-time distributions on equivalent loads before changing defaults.
