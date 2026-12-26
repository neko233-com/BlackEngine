## 1. 实现

- [x] 1.1 新增 `packages/BlackEngine-AR-XR/wang.toml`、`README.md` 与 `README-CN.md`
- [x] 1.2 实现 `src/Lib.wang`：Q16 类型、`Session` 状态机、固定 tick `Step`、能力门控、有限射线/平面求交、锚点/控制器、对称立体视口、快照恢复与 `FrameHash`
- [x] 1.3 实现 `src/PlatformBridge.wang`：受限 JSON `arxr/1` 信封、严格校验、能力解码与原子帧应用
- [x] 1.4 新增 `tools/test-ar-xr.ps1` 与 `docs/ar-xr.md`

## 2. 验证

- [x] 2.1 4 个 Wang 文件全部通过 `wang check --ownership`
- [x] 2.2 15 项 `@Test`（Lib 9 + PlatformBridge 6）VM 与 `wang test --strict --native` 双端通过
- [x] 2.3 `pwsh -NoProfile -File ./tools/test-ar-xr.ps1` 输出 `ok:true` 单行 JSON
- [x] 2.4 `openspec validate ar-xr-plugin --strict --no-interactive` 通过

## 3. 未验证边界（未来平台宿主接入后另验）

- [ ] 3.1 ARKit（iOS）与 visionOS 原生绑定、权限、SLAM 与真机运行
- [ ] 3.2 ARCore（Android）原生绑定、权限、平面/锚点与真机运行
- [ ] 3.3 WebXR 浏览器与小游戏原生 XR 接口、立体呈现与硬件读回
- [ ] 3.4 FFI / 原生桥、设备帧率、透视、深度与发布签名
