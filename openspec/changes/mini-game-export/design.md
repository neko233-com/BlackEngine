## Context
The browser runtime depends on DOM APIs, WebGPU and a Wasm loader. Mini-games expose platform APIs instead.

## Goals / Non-Goals
Share staged Wang gameplay, speed, palette, sprite data and audio with desktop. Only the 2D sprite profile is in scope; no network content, 3D, enabled particle emitters or store submission.

## Decisions
Use Emscripten wasm2js at build time to emit local JavaScript with no deployable Wasm. Keep the default Web compiler path unchanged. Convert BTX1 and BAK1 into PNG and PCM WAV, with exact cue IDs, from the selected project group. Keep a validated main scene as packaged data. Stage source and compilation separately from a whitelist-only package. Assemble into a new sibling directory, validate references and enforce a conservative 4 MiB raw package budget, then rename without overwriting.

## Risks / Trade-offs
The trusted project source is compiled, not sandboxed. The output check never invokes the generated game. Toolchain size and platform performance can vary. Offline adapter checks are separate from IDE/device evidence. No ID implies local development only.
