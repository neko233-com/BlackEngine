## Context
Web projects already run a Wang gameplay module and present through WebGPU. Only enabled projects need particle exports and a render pass.

## Goals / Non-Goals
Reproduce the shared VFX1 clock and native projection. No software renderer or WebView fallback. Not a general particle asset hot loader.

## Decisions
- Root owns staging, compile flags, packaging and development profile identity. Web agent owns game, player and WebGPU rendering. Android agent owns browser tests.
- Keep the initial emitter when swapping local gameplay code. Require a new profile to change the particle asset.
- Export the bounded C ABI through Emscripten, never copy a native executable into a web deployment.

## Risks / Trade-offs
GPU device validation needs a browser, distinct from Node's simulation checks. Camera depth converts from clip space to WebGPU. Avoid stale typed arrays after memory growth.
