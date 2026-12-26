## 1. 实现

- [x] 1.1 新增 `packages/BlackEngine-XR/wang.toml`、`README.md` 与 `README-CN.md`
- [x] 1.2 实现 `src/Lib.wang`：Q16 类型、`Session` 状态机、固定 tick `Step`、能力门控、有限射线/平面求交、锚点/控制器、对称立体视口、快照恢复与 `FrameHash`
- [x] 1.3 实现 `src/PlatformBridge.wang`：受限 JSON `xr/1` 信封、严格校验、能力解码与原子帧应用
- [x] 1.4 新增 `tools/test-xr.ps1` 与 `docs/xr.md`

## 2. 验证

- [x] 2.1 4 个 Wang 文件全部通过 `wang check --ownership`
- [x] 2.2 17 项 `@Test`（Lib 11 + PlatformBridge 6）VM 与 `wang test --strict --native` 双端通过
- [x] 2.3 `pwsh -NoProfile -File ./tools/test-xr.ps1` 输出 `ok:true` 单行 JSON
- [x] 2.4 `openspec validate xr-plugin --strict --no-interactive` 通过
- [x] 2.5 复验过期追踪、帧与快照格式互斥、能力拒绝原子性、Q16 极小整数及近乎平行射线。当前 Release 的官方 Headless 入口通过 4 个所有权检查及 VM/native 各 16 项。本地路径消费工程的 VM/AOT 输出一致。
- [x] 2.6 验证 wire tick 上限的启动、步进、平面与锚点有效期，以及已达到上限的计数器。最后一个 tick 的对象可正常过期，快照仍可恢复。官方 gate 增至 VM/native 各 17 项。
- [x] 2.7 恢复时拒绝已越过截止时间的启动快照、未到截止便开始追踪的快照，以及携带追踪对象的停止快照。合法的提前停止可回读。独立本地依赖 VM/AOT 回放一致。

## 3. 未验证边界（未来平台宿主接入后另验）

- [ ] 3.1 ARKit（iOS）与 visionOS 原生绑定、权限、SLAM 与真机运行
- [ ] 3.2 ARCore（Android）原生绑定、权限、平面/锚点与真机运行
- [ ] 3.3 WebXR 浏览器与小游戏原生 XR 接口、立体呈现与硬件读回
- [ ] 3.4 FFI / 原生桥、设备帧率、透视、深度与发布签名
