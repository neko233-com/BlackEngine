# Windows x64 · verification

- Wang test tests: 484 interpreted and 484 native passed (63 native files, 0 unsupported); build/mesh-batch-935169f6a854424e9d4e40a60c60127c.
- Native 1920×1080 rig_ui.ps1 -Mesh: build/rig-ui-99a4c48af298443f94b9c0aae861fe82 (frames.json and 14 frames). Two-bone motion, UV stripe, layering, weights, wire toggle, malformed indices, binding error, animation overflow and recovery passed. Reviewed weights.png and world.png at full resolution. Region regression build/rig-ui-80a8c43403db4feb8a6a1f32193a4e5b passed. No foreground drag test this round.
- 0.1.0 MSI proof build/msi-dc5d8f0aaf3d4a3496a267b75ab81ef0. Cabinet and source rebuild: build/toolbar-package-03dda90b360e40df913249db48d203d6. SHA256 471589926247bd7947b739d776ddc58f9218a71f96db1704eb523061fcd2144f. Local install verified: build/studio-release-44fc34f896514fa9a9c5a6e824c6c13e/installed.log. Matching executable, six source hashes, restored maximized StudioMain, responding. No publication.
- Scope: inspector preview; no general Player component, linked meshes or deform timeline support.
