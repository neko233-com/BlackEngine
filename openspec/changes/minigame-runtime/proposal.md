## Why
The browser player expects WebGPU and DOM input. A mini game has neither a document nor a page canvas. The same game must work from a local project package, without translating gameplay into host code.

## What Changes
Add a CommonJS adapter for WeChat and Douyin mini games. Drive the compiled Demo2D gameplay ABI from platform frame, touch, visibility and audio APIs. Render the ordered sprite batch to the first on-screen WebGPU canvas.

## Capabilities
### New Capabilities
- `minigame-runtime`: local mini-game host for a packaged Wang 2D sprite game.

## Impact
Own only minigame/runtime and minigame/tests. The packaging lane provides the entry, compiled module, identity and local image and audio assets. No change to native players, browser output or public Wang ABI.
