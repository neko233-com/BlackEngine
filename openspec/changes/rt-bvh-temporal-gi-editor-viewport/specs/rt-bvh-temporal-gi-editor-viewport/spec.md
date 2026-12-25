## ADDED Requirements

### Requirement: BVH-accelerated compute GI with temporal denoising

The engine SHALL provide a deterministic Q16 BVH and temporal GI denoiser core, and WebGPU high/ultra players SHALL traverse the BVH and temporally denoise probe radiance.

#### Scenario: Hardware WebGPU convergence

- **WHEN** `node web/verify-rt-gi.mjs` runs on `apple metal-3` with alternating sun intensity
- **THEN** BVH nodes <= 2×triangles, all probe means > 0.1, and temporal history frame delta < 50% of raw incoming frame delta with zero validation errors

### Requirement: Editor material texture binding, 3D viewport and save/reload

The Engine Editor ShaderGraph panel SHALL bind a texture, render a deterministic 3D material sphere, and persist/reopen the editor document.

#### Scenario: VM, native and Kiri Windows parity

- **WHEN** `tests/EditorShaderGraph.test.wang` and `scripts/kiri/editor-sg-check.wang` run
- **THEN** 2/2 VM+native tests pass, `src/editor/*.wang` ownership passes, and the Windows PE32+ harness prints `kiri-editor-sg-ok`
