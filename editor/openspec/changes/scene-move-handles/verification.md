# Scene 移动手柄验证 · Windows x64 · 2026-12-13

以下为本机测试，路径相对 BlackEngine-Editor，build/ 是临时证据，重新运行会生成新目录。

## 交互

- Wang 测试：`wang test tests -j 4`、`wang test tests -j 4 --native` 同一批 47 个文件、367 例均通过，无跳过或 unsupported。见 `build/move-hover-suite-a7d1010954ee443aba6cca601f706233`。
- `pwsh -NoProfile -File tests/move_ui.ps1 -Players`：`build/move-ui-7526bd0f86f1470da305f71910cdeb43`。原生窗口从工程加载、编辑、保存到重开。独立检查正交和透视、世界和局部轴、三个平面、Shift 拖中心、吸附和 Ctrl 反转、输入焦点、跨父级组移动、撤销重做及取消。测试不安装玩家。
- 加入悬停反馈后再跑 `pwsh -NoProfile -File tests/move_ui.ps1`：`build/move-ui-8d00c80c61494f8688a03a3fe5800801`。hover1–7 和 hover0 分别验证三个轴、三个平面、中心及移出到工具栏。两次保存的 assets/main.scene SHA-256 均为 `B4F0C27A5C66A03CB3AB313FD6ECD45D1D57867821F743D6690DEAE99E8CE7BA`。
- 串行运行 15 个脚本，均通过。见 `build/debug-check-621174585f984634ac8db88c88c85d29`，1–15 顺序为 tests/ 下 snapping_ui、grid、perspective、scene、multiselect、parent_ui、marquee_ui、pierce_ui、scene_visibility、active_ui、component_ui、row_edit_ui、layout_ui、toolbar_groups 和根目录 verify-authoring。

## 从主场景到玩家

在上述 -Players 目录核查工程资产图，不用单独的 -Graph 覆盖主场景。独立展平父子变换的 world.scene 生成 world.bemesh，21,702 个三角形，SHA-256 `1DD5CC0AA729DEF3F81CB9881C0A3DA327928AC114A459B2CFBAA81FC31048DD`。Windows、Android、iOS 工程资源、Web 四份 BE2 完全一致（players.json）。iOS 没有签名、安装或真机运行。

- Windows：另行安装临时游戏 MSI，D3D12 运行 21 次回读，安装后场景与上述摘要一致（installed-windows.log、windows-verified.json）。
- MuMu：Android 15 x86_64，另行安装 APK，安装前后 APK 摘要相同，GLES 实跑两次回读，场景摘要一致（mumu/report.json、mumu/mumu.png）。两端临时游戏均已卸载。
- `node tests/component_web.mjs build/move-ui-7526bd0f86f1470da305f71910cdeb43 --move`：Edge 158、NVIDIA 非回退 WebGPU，首帧 65,106 顶点，检查实际顶点数据和 Follower、Active 两对象的 3×3 颜色采样（move-web.json、move-web.png）。
- 引擎仓库另跑 `pwsh -NoProfile -File tools/test-scene-matrix.ps1`：131,072 个不同场景编解码和 BE2 参数样本，3,145,728 个顶点，前 8 个与解释器交叉核对。见 `../BlackEngine/build/scene-matrix/bfa075c7f9a54783815fc764286bdee1/summary.json`。这不是 131,072 次编辑器交互或端到端安装。

## 编辑器分发

依次运行 build.ps1、tools/pack-editor.ps1、tests/toolbar_package.ps1（pwsh -NoProfile -File）。记录 `build/move-release-c0825b493b9841bd901bbcaa21afc0b1`。0.1.0 Windows x64 MSI SHA-256 `ecee5d5f108789175387bedad382b75eeafd980a408268d830db1f29d9ef5d07`。校验安装包、随包源码重建原生程序摘要及业务工具栏隔离：新模板无示例按钮，显式注册后出现 Review 下拉和四个子项。没有覆盖安装或重启用户正在使用的编辑器。
