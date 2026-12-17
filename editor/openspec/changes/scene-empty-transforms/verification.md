# 2026-12-13 · 空物体与分组

Windows x64，相邻 Wang release CLI、BlackEngine、wang-gui。下列路径相对于 Editor 根目录。build 为本机证据，不随发行包分发。

- `build/empty-suite-1084f2fce4474731870a96ecf753aefd`：38 文件，292 项解释器通过、相同 292 项原生通过，0 unsupported。新增 9 项结构、6 项预览与显示用例。
- `build/empty-ui-12dc01b6c54e4ba9ae127ce0347a9d01`：原生 HWND 自动输入 Ctrl+Shift+N、Ctrl+Shift+G、空子节点菜单、改名、Esc、Undo/Redo、移动、保存再打开、拒绝跨父级。折叠后隔离能显示两个方块，恢复旧标记；H、眼睛、手形、Alt 单行、GPU 拾取检查通过。visibility.json 的 3×3 区域隐藏时为 292929，恢复后 9 个像素均为 ffa96b。不是人工用户体验评测。
- 该工程 Windows D3D12、Android、Web、iOS 源码包内的 BE2 与手写世界坐标参考逐字节相同：21,702 个三角形、2,864,748 字节，SHA-256 `461EC5C64AA99840DEDEF1BCD15EEE18C240052AE2E0A982C8BD5ED467A627EF`，移动后位置变化，编组未增加网格体积。
- `build/empty-ui-fb29cad0cf0840268619ea93c3a692e9`：实装的是第一次生成的独立 QA 游戏，场景摘要与第二次相同。Windows MSI 21 项回读，通过 windows-verified.json 验证 5 份 BE2。MuMu 实例 0，Android 15 x86_64，安装 APK 与产物哈希匹配，前台截图见 mumu/mumu.png，tick 0 和 24 读回 218b1df6、6e4fe830。验证后分别卸载了临时应用。未做真机、iOS 运行或 Web 浏览器运行测试。
- `build/debug-check-4d9eae064b964d898f4193f9d51c5396`：父子与分支四端导出、3D/精灵行编辑、多选、吸附、框选、工具栏、搜索、穿透拾取、显隐、网格和创作验证通过。第 5 项 hierarchy_context 原有菜单断言漏掉空物体，更新预期并补测创建、Esc、撤销和重开。修正后在 `build/debug-check-f368fb4646c34147a5914b556203cf60` 串行复跑 hierarchy_context、scene_visibility、multiselect、scene_mask_gpu、rect_gpu、inspector-search、scene、perspective、visibility_matrix 全通过。
- `build/visibility-matrix-1e0ef29dd8be43898c559106fc3ff0af/summary.json`：正交及透视共 118,098 个显隐/拾取参数组合，1,180,980 次 ID 读回，2,048 份完整掩码；不是 118,098 条独立的全链路用例。
- `build/empty-release-d9267ef5cf8245419434fccc448bf843`：0.1.0 Windows Editor MSI，SHA-256 `1d00bb9c56722da508391ecee30ed7dda66b7db2f52f7d4e6745d42189e5e276`。63 文件校验、随包源码复现原生 EXE、业务菜单显式安装测试通过。未更新常驻 StudioMain。
