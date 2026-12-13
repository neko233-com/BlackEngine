# 2026-12-13 · 子树编辑复验

本机 Windows x64，使用相邻 Wang release CLI 与 BlackEngine。以下路径相对于 Editor 根目录，build 是临时证据，不随安装包发布。

- `build/branch-suite-709be2a01d4d4a01a8903bb0a2a50c79`：277 项解释器通过，36 文件同样的 277 项原生通过、0 unsupported。包含 11 项分支剪贴板、9 项结构操作、双语菜单、边界值及原有回归；双端不重复计数。
- `build/debug-check-8330c9dc8ff64b25b5aed26329a597f2`：按日志 1–11 串行跑 branch_ui -Players、parent_ui -Players、row_edit_ui -Players 和 -Sprites、hierarchy_context、multiselect、snapping_ui、marquee_ui、toolbar、toolbar_groups、verify-authoring。均退出 0。原生消息只发给测试窗口，不代表人工操作验收。
- `build/branch-ui-c2f065ee2bef403bb282d495bd00063c`：折叠/重叠父子复制、删除及撤销，剪切到后代被拒绝，保留原 ID 移动，删除原件后快照仍可粘贴，右键世界与快捷键局部两种结果，保存重开并 GPU 拾取新子物体。仅测了搜索框内按下 Ctrl 再按 Shift 不丢焦点，不读取用户系统剪贴板。新增 24 个三角形，最终 21738 个；Windows D3D12、Android、Web、iOS 源码归档四份 BE2 均与独立手写展平参考一致，SHA-256 为 `0DEF46F4BF8C0AE991246563BFB2A91AD31041F79355E54F3B71A157C4E3F502`。
- `build/branch-ui-a08a8e9106e947d8a6d672a1aed60a0a`：实装取首次导出的独立游戏，不是第二次导出的重复安装。Windows QA MSI 装后 21 项回读通过，windows-verified.json 为包含安装资源的 5 份验证。MuMu 实例 0 通过前台检查，mumu/report.json 中 tick 0 和 24 的读回值不同。两边包内场景均匹配上述摘要，验证后卸载了各自的临时游戏。没有运行此次 iOS 源码或 Web 包，也没有在安卓实体机执行。
- `build/branch-release-11ad35fd23344c2eaa416d2cedd5633d`：生成 0.1.0 Windows x64 原生 Editor 和 MSI，提取清单验证 63 个文件，随包源代码重建与原 EXE 摘要一致，选装业务菜单验证通过。MSI SHA-256 为 `2a451318402da517fa12f9dbeff0f07604918c6886f77b3b31c61e5e2dd346f5`。不覆盖常驻的 StudioMain。
