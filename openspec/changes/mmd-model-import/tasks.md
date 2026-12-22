## 1. Library and integration

- [x] Read bounded PMX and PMD fixtures and reject invalid references and truncation under strict VM and native.
- [x] Select both types in the native headless editor inspector using the existing project asset workflow.
- [x] Exercise converted hierarchy, pose, palette batches, UVs, materials and winding on the shared skin path.
- [x] Validate CLI import and stable GUID identity without modifying a rejected asset.

## 2. Limits

- [x] Record headless evidence, visual status, unsupported deformation and model features.

## 3. Animation and scene integration

- [x] Bind VMD bone curves, CP932 names and explicit aliases to shared skin poses. Refuse ambiguous names and unsupported deformation.
- [x] Test VMD playback, scrubbing, focus pause, sidecar refresh, diffuse ranges and unchanged diagnostic colors in the headless inspector.
- [x] Validate explicit motion inspection before GUID writes. Repeat after moving the VMD file.
- [x] Apply PMX and PMD by GUID, cook mixed scenes, preserve the last valid output on failure and verify rename stability.
- [x] Validate numbered PNG maps before GUID writes, preview them on animated geometry, reload changed slots, and retain the previous complete set after failed edits.
- [x] Confirm a textured PMX uses the native GPU palette and a generated idle in the [Studio proof](../mmd-studio-preview/verification.md). Keep the Editor scene viewport static.
- [ ] Verify an explicitly bound VMD on a fully textured character through native GPU readback.
- [ ] Check actual Editor window interaction, packaging and installation on supported hosts.
- [ ] Validate IK, morphs, physical simulation and exact SDEF/QDEF only after their dedicated implementations exist.
