# Windows x64 · verification

2026-12-13 · [交互矩阵、参考和缺口](../../../docs/workspace-interaction-audit.md)

- wang check src/main.wang 及 layout_ui、solo、authoring、material_ui、multiselect、shot_ui、pierce_ui、scene_visibility 八个窗口探针静态检查通过；探针未启动。
- pwsh -NoProfile -File tools/verify-headless.ps1 -Full：66 组、531 条用例，解释器与 native 各 531 通过，0 跳过、失败或不支持。记录 build/headless-efabda229d8d4d4f92bb81c293e8f4ad。
- tests/install_guard.ps1 模拟进程检查、build.ps1、tools/pack-editor.ps1、tests/toolbar_package.ps1 通过。MSI 源码重建与原生 EXE 一致；显式注册 5 条项目命令。记录 build/ux-release-72571b4ad0ff4c6ab950234d2657440e、build/msi-0e89a73146674de5ad30210d480d48fd、build/toolbar-package-e7c736a413154b739bdaaa2a26f46c38。
- dist/BlackEngine-Editor.exe SHA-256 701a428fc23ace8eabe9b310c5c428bc1dab8a1fdebcded085de63946035d496
- dist/BlackEngine-Editor-0.1.0-windows-x64.msi SHA-256 8b20614090f9cc0131a0b7edd0ff5e900c539b01f532bca5beca1d25fb18c272

上述门禁为无窗口检查。随后经用户明确授权，tools/update-local-editor.ps1 正常关闭旧 PID 58004，安装并验证 100 个文件，从开始菜单重开 StudioMain。新 PID 33376，单实例、最大化、响应正常，运行文件 SHA-256 与 dist 一致。记录见 build/ux-release-72571b4ad0ff4c6ab950234d2657440e/installed.log。未验证实机交互事件、画面或视频逐帧一致性。
