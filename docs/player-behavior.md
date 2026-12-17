# 可热更新的玩家行为表

先查资源图，再按稳定 ID 读取目标状态及入边。只改 JSON 的目标行，不编辑生成物。

```powershell
pwsh -NoProfile -File tools/read-graph.ps1 assets/behavior.graph.json -Inspect
pwsh -NoProfile -File tools/read-scene.ps1 assets/behavior.scene.json -StateId 20
pwsh -NoProfile -File tools/test-behavior.ps1
pwsh -NoProfile -File tools/test-live-graph.ps1 -Behavior
```

- 可选 behavior = {key,initial,states}，1–12 行，id、key、initial 为 1–65535 正整数。primary、secondary 是输入目标，after 与 next 成对给出。目标 0 表示无跳转；有效非零目标必须存在。speed 为每 tick 角度（−30..30），rgb 为六位十六进制覆盖色，lift 为高度增量毫米（−10000..10000），仅旋转组应用升降。没有表时沿用默认行为。
- 示例 key=27。主组从 10 正转开始，点按或空格进入 20，停转、绿色并升高 350 mm，再按恢复。辅助操作进入 30，反转 120 tick 后回到 10。night 组改初态为 30，20 改为紫色并升高 700 mm。声音输入保留。
- 前台固定 60 Hz，单帧最多补 240 tick，余数保留，后台不累计。Wang AOT 每次推进至首个超时或预算耗尽；Web 对齐整数语义。切换时只有 key 相同且当前状态仍存在才保留 id、年龄及角度，否则回到新初态。离线重启使用最近成功一代的初态，不是存档恢复。更新不接收可执行脚本。
- 随独立 BE2 或整组 BE4 签名资源一起验证；错误目标、越界、填充错、签名错或 GPU 分配失败不替换当前有效代。二进制布局、整数范围、游标打包及例外见 [OpenSpec](../openspec/changes/player-behavior/design.md)。多层贴图场景用整组更新。

## 2026-12-12 本机记录

- 编辑预览：同一 Windows PID 47072，20/30/15（id/年龄/角度）不变，测试副本高度 350 → 950 → 350；每次仅取一块 4704 字节，复用三块，目标 99 被拒绝。报告 build/graph-preview/643e77c2d32b4e579e5081e0fc446a3f/report.json。
- [Windows](windows-player.md)：安装后 WGL 52 次读回，主操作和换代差异 4766 / 4916 像素；拒绝 16 个签名坏代及 16 个本地坏包。build/windows/installed/behavior.json。
- [Android](android-player.md)：MuMu Android 15 x86_64 实装；独立开发包同进程换代保留 20/75/284，离线重启从 30 开始。build/android-behavior/bundle/live.log。不是 ARM 真机证据。
- [Web](webgpu-web-validation.md)：Edge 非 fallback WebGPU；交互、超时、相位迁移、坏代、GPU 分配失败和冷启动，见 build/web/brand/webgpu-behavior.json。
- iOS 仅源包。tools/test-apple-bridge.ps1 在 Windows MSVC 执行导出 C ABI 100000 tick，内置场景与独立烘焙一致；未编译 Swift、未签名、未在 Apple 设备运行。
