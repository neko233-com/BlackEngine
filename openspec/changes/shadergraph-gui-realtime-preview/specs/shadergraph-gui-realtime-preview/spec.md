## ADDED Requirements

### Requirement: Pure Wang interactive editor state and canvas drawing

The ShaderGraph package SHALL provide a transactional editor state machine with node hit-test, drag, add/delete/field edit, undo, deterministic canvas rendering and PBR G-buffer emission.

#### Scenario: VM, native and Kiri Windows parity

- **WHEN** `tools/test-shader-graph.ps1` and `scripts/kiri/sg-gui-check.wang` run
- **THEN** `tests/GuiEditor.test.wang` passes 3/3 VM and 3/3 native, and the Windows PE32+ Wine probe prints `kiri-sg-gui-ok` with identical `FrameHash` to macOS

### Requirement: Real-time WebGPU preview of interactive edits

The local editor host SHALL recompile each graph edit through the current Wang compiler and render fragment or PBR G-buffer output on WebGPU.

#### Scenario: Hardware WebGPU editor verification

- **WHEN** `node packages/BlackEngine-ShaderGraph/web/verify-gui-preview.mjs` runs on `apple metal-3`
- **THEN** node add, pointer drag and PBR toggle produce `edits>=2`, `compiles>=4`, non-zero fragment and G-buffer pixels, empty error and zero console errors
