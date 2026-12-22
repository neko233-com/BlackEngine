## 1. Document and tests

- [x] 1.1 Verify the existing particle queue and rendering contract.
- [x] 1.2 Record red tests for graph behavior before implementation.

## 2. Implementation and verification

- [x] 2.1 Implement import, editing, validation, event dispatch and staged reload.
- [x] 2.2 Implement retained VFX1 draw packets and fixed-tick replay.
- [x] 2.3 Verify strict VM/native, ownership and a headless example.
- [x] 2.4 Record integration boundaries, diagnostics and unresolved platform validation.

## Evidence

- Tests were written before the graph module. A follow-up duplicate-root-key test also exposed an ambiguity after nested objects. The scanner now tracks enclosing object IDs. The original software renderer rejected negative positions in the VM. A symmetric magnitude check fixed the valid negative-coordinate case.
- Ownership checks passed for the graph test (6 modules), combined software replay (21 modules) and VfxRender regression (16 modules). Strict VM and native each passed 5 + 1 + 4 tests. [Commands, scope and hash](../../../packages/BlackEngine-VFXGraph/README.md).
- The original out-of-package vfx entry failed with E_PACKAGE_GRAPH_LOAD. A temporary src/particles manifest regressed VfxRender to three load errors, so the candidate was removed.

## 3. Package closure

- [x] 3.1 Move the sole VFX1 implementation inside packages/vfx and keep all eight original engine functions forwarding to its objects. Document the explicit nominal type import change.
- [x] 3.2 Verify package-graph on the graph runtime (5 modules), PlayerEmitter (2) and VfxRender (14). A separate consumer built and executed its native entry with the same 1153008816 hash. The original particle tests now pass 4 + 6 cases per backend with ownership.
- [x] 3.3 Check enabled, disabled and conflicting particle stage inputs, plus a staged three-module editor ParticlePreview ownership check. The Windows payload XML and PowerShell paths were checked statically. No installer, platform player or device tests ran.
- [x] 3.4 Complete VFX1 lowering. A bounded slot table and stable integer order replace List.Swap in Advance without mutating retired references. Server WBC 21/21, embedded WBC and VM agree on 1598996709. Ownership and strict VM/native passed Vfx 6, PlayerEmitter 6, Graph 5 each.
- [x] 3.5 Run `pwsh -NoProfile -File ./tools/test-package-wbc.ps1 -Only VFXGraph` with the shipped Release compiler `889B115949EF`. All 112 methods resolve. VM and WBC produce 42 particles and hash `1153008816`.

## 4. Project assets

- [x] 4.1 Asset.test.wang initially failed because cli/Asset.wang was missing. Ownership and strict VM/native now pass all three preview, rejection and playback tests.
- [x] 4.2 Resolve GUID before preparing the edit and again under a short writer lease, recheck original bytes and commit only explicit edits using the existing asset writer.
- [x] 4.3 tools/test-vfx-graph.ps1 ran the actual be asset vfx command on macOS. Stable GUID and untouched unrelated files, 11 rejected inputs. Hit at tick 12 with seed 739 changed 42 → 20 particles and 1153008816 → 1611843401, matching preview.
