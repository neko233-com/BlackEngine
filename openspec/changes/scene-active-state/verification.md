# 2026-12-13 · 节点启用

在 Windows x64 上用同级 Wang release CLI、wang-gui、BlackEngine 验证。以下 build 路径为本机证据，不属于发行文件。

## 编辑与渲染

- `build/active-final-b8c2a957817e4ea1b056b7fac22b018d`：Editor 41 文件 312 项，解释器和原生各通过 312 项，0 unsupported。新增 8 项源结构、8 项预算与历史、4 项场景显示测试。另在 `build/active-geometry-8e3645c024034f0398249efa3d7a9f4c` 以真实 GLB 验证 24 × 2,832 面的超限激活被拒绝。
- `../wang-gui/build/shortcut-suite-c40b01b4e1004f68987b1458d10e6453` 解释器和原生各通过 9 项。`../wang-gui/build/shift-alt-8b60e6641c4f45db88dc89a55cce80ed` 独立原生窗口验证系统键、重复位、子窗口、默认轮询、修饰键与拖动顺序。使用定向窗口消息，未模拟全桌面键盘或切换用户输入法。
- `build/active-ui-886356badd6640baa60f03d6e741f17a`（下称 QA）：Inspector、菜单、WM_SYSKEYDOWN、重复抑制、父级停用时仍能编辑子级本地值、多选、撤销重做、子节点原文保留、显隐及隔离不覆盖启用状态、保存重开。activation.json 中 Scene 及 Game Preview 的橙色方块 3×3 区域从 ffa96b 变 292929，恢复后重现。
- `build/debug-check-db5aec1923224e77b67f2df9ca583b4f`：21 条原生回归命令，第 7 条多选暴露右键菜单只显示 12 行、原有拾取命令被挤出首屏。其他 20 条通过，含 3 组历史工程四端打包；`build/visibility-matrix-09587c0430114472a5edc2cd15bb8368` 为 118,098 种显隐/拾取参数组合，不是端到端用例数。
- 内置菜单按窗口高度调整后，`build/debug-check-a703537674fb4a9796da38dd66e35ea3` 的 multiselect、active_ui、hierarchy_context、empty_ui、branch_ui、row_edit_ui、toolbar_groups、toolbar、scene_visibility、verify-authoring 均通过，未放宽原首屏点击断言。最终菜单截图在 `build/active-ui-395ee88009c24f17bd6423423e79b577/menu.png`。

## 导出、安装、热更

- QA 的 players.json：Windows D3D12 EXE、Android APK、Web、iOS 源码 ZIP 内 BE2 与无停用分支的手写展平参考一致。21,702 → 21,690 三角形，减少 1,584 字节（仅 BE2），SHA-256 `67369F9C7E621FEBD80E6022A7652F02EF1364A1A20D1A913220596EAD3A367B`。
- QA 的 installed-windows.log：实际安装独立游戏 MSI，21 项回读；windows-verified.json 包括装后副本共 5 份一致。mumu/report.json：MuMu 0 Android 15 x86_64 实装、前台及 APK 哈希通过，tick 0 为 218b1df6，24 为 ae802b91。仅移除独立 QA 游戏，不操作用户工程。
- QA 的 webgpu-active/report.json：隔离 Edge 158.0.4370.61，NVIDIA Blackwell 硬件 WebGPU。1280×720 首帧与替换为启用参考网格的对照相差 2,934 像素，方块投影区域外差异 0，另一方块 2,243 个青色像素保留。不是跨设备帧率测试。
- 引擎 `../BlackEngine/build/scene-active/4a64dd5326e4413f90d560c293d957d8` 及 `d8ad751a7778457a8cf75dba43d5e56a`：工具链独立验证 Live、签名 BE4 切换与离线缓存、23 项拒绝路径及浏览器重建。未验证本轮 iOS 真机、Android 真机，未实现运行时实体激活 API。
- `build/active-release-14905644a72e4063a230210c5bab7ef2`：Editor 0.1.0 Windows x64 MSI SHA-256 `ffd47e3b5ac24e94281c73ca510381f049ebe38c893e035bcd6d39bce8ac9a85`。校验 63 个文件，提取的 Wang 源码复现 EXE，独立业务菜单注册回归通过。未替换用户当前运行的 Editor。
