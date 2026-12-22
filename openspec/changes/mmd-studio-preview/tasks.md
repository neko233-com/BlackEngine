## 1. Import
- [x] 1.1 Refuse invalid keys, missing numbered files, partial maps and oversized images. Keep the last valid Inspector group on failed refresh.
- [x] 1.2 [Import a complete named set](../../../docs/mmd-models.md#命名贴图与-guid-复验) with `be asset mmd PROJECT ASSET --textures` in a private project. Resolve the model and 10 PNGs by GUID, verify unchanged inputs, and confirm rejection of missing slot 0 preserves all 11 sidecars.
- [x] 1.3 Inspect a dense PMX in the editor without opening a window. Check stable refresh, rotation and nonempty coverage.

## 2. Native preview
- [x] 2.1 Check pose, palette and textures with the headless `be model check` entry.
- [x] 2.2 Read back a 1920 × 1080 native GPU target on macOS. Compare texture sampling, idle pose and spatial filtering independently.
- [x] 2.3 Record the [measured scope and gaps](verification.md), including staging allocations, deformation limits and untested platforms.
- [x] 2.4 Check the prebuilt Model and MmdInspect path from the Full desktop stage.
- [ ] 2.5 Verify interactive play and equivalent GPU output on each supported desktop platform.
