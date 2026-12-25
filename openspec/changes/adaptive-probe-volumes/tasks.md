## 1. Optional CPU library

- [x] 1.1 Write targeted failing cases before introducing the package and the authored load and diffuse bounce methods.
- [x] 1.2 Implement adaptive placement, normal-sensitive interpolation, visibility, lighting scenarios and explicit budget behaviour.
- [x] 1.3 Verify code and authored scenes, failed edit rollback, trilinear queries, coarse wall rejection, colour transfer, VM/native agreement, strict ownership and package-graph.

## 2. Host integration

- [x] 2.1 Check a rendered surface or moving actor against live volume samples in a separate native acceptance pass. Tidal Garden 的 1920×1080 原生离屏 proof 在相同相机与姿态下关闭探针贡献后观察到超过 1000 个 RGB 像素变化（`examples/TidalGarden/src/Player.wang` 的 `no-probes` 对照，记录见 [Tidal Garden README](../../../examples/TidalGarden/README.md)）。该证据来自既有 M4 验收，本轮未重跑 GPU proof；移动角色对实时探针的独立对照仍未做。
