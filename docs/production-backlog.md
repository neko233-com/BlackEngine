# 引擎与编辑器待办快照

共 177 个未归档专项，56 个有待办，116 项未勾选，0 个缺少有效清单。

由 `pwsh -NoProfile -File ./tools/be.ps1 goals report` 生成。包含功能缺口和待验证事项，勾选状态不代表实机验收。另见[生产差距与测量口径](editor-production.md)。

保留历史任务原文。旧条目里的 private GUI 指当前编辑器使用的独立公开 wang-gui Git 依赖，按工程锁定版本验证。

## engine (88)

### engine / android-app-bundle

- [L7](../openspec/changes/android-app-bundle/tasks.md#L7) 2.3 Validate physical ARM64 and production upload signing with authorized release credentials.

### engine / android-code-preview

- [L8](../openspec/changes/android-code-preview/tasks.md#L8) 2.4 Verify on ARM64 hardware.

### engine / asset-graph

- [L5](../openspec/changes/asset-graph/tasks.md#L5) 1.3 Compile and run signed Apple device build.

### engine / asset-guid-refactor

- [L15](../openspec/changes/asset-guid-refactor/tasks.md#L15) 2.1 Verify Editor Project panel GUID footer/copy and rename/move prompt execution/pixels/clipboard in a foreground native window; connect Inspector drag references and import flow.
- [L16](../openspec/changes/asset-guid-refactor/tasks.md#L16) 2.2 Keep the manifest literal-path contract and embed GUID references in player runtime/export formats, then verify on Windows, Web, Android and iOS builds.

### engine / async-asset-watch

- [L11](../openspec/changes/async-asset-watch/tasks.md#L11) 2.1 Wire async asset requests and watcher events into native/Web player rendering loops and GPU texture uploads; verify replacing a PNG mid-run refreshes the visible frame on Windows, Web and Android.
- [L12](../openspec/changes/async-asset-watch/tasks.md#L12) 2.2 Connect SceneStack and optional groups to Editor scene view/Play and verify multiple additive scenes plus world chunks in a real window/device.
- [L13](../openspec/changes/async-asset-watch/tasks.md#L13) 2.3 Validate real CDN/offline retry behavior and OS file watcher adapters (including mtime-preserving same-size replacement) on each target.

### engine / audio-mix-diagnostics

- [L13](../openspec/changes/audio-mix-diagnostics/tasks.md#L13) 2.4 以私有 GUI 在真实桌面验证剪贴板、输入焦点、字体、切屏与缩放

### engine / canvas-authoring-and-acceptance

- [L12](../openspec/changes/canvas-authoring-and-acceptance/tasks.md#L12) 2.4 Check desktop capture loss and visible editor interaction with the private GUI package.
- [L18](../openspec/changes/canvas-authoring-and-acceptance/tasks.md#L18) 3.3 Add native player text fields, composition and IME replay without global input.
- [L38](../openspec/changes/canvas-authoring-and-acceptance/tasks.md#L38) 5.6 Validate live candidate position and input method commits on the visible desktop across DPI changes.
- [L47](../openspec/changes/canvas-authoring-and-acceptance/tasks.md#L47) 6.4 Check physical capture transfer and double-click timing in a visible Studio window.

### engine / creator-toolkit

- [L12](../openspec/changes/creator-toolkit/tasks.md#L12) 2.3 Desktop Wang GPU Editor, real application binding and verification on Windows, macOS and Linux.
- [L13](../openspec/changes/creator-toolkit/tasks.md#L13) 2.4 Additional model/view inset coverage, tablet and phone hardware matrix and screenshot tests.
- [L15](../openspec/changes/creator-toolkit/tasks.md#L15) 2.6 Bound per-redraw native allocation growth and repeat sustained memory/GPU tests on representative projects. The Windows picker probe improved, but is not a stability gate.
- [L16](../openspec/changes/creator-toolkit/tasks.md#L16) 2.7 Connect the extensible Wang inspector descriptors to the desktop editor; verify custom drawer interaction and conflict handling.

### engine / editor-play-live

- [L10](../openspec/changes/editor-play-live/tasks.md#L10) 2.2 Verify dock, pause, stepping, performance, save roundtrip and live code/resource changes in an authorized Editor session.

### engine / embedded-game-controls

- [L7](../openspec/changes/embedded-game-controls/tasks.md#L7) 2.2 Verify independent seat controls, shortcut forwarding, focus transitions, mute during playback and counters across pause, visibility and linked sessions.

### engine / engine-production-workflows

- [L5](../openspec/changes/engine-production-workflows/tasks.md#L5) 1.3 私有 GUI 实机窗口与字体、圆角、跨屏浮窗、任意扩展面板和后台模板验收
- [L6](../openspec/changes/engine-production-workflows/tasks.md#L6) 1.4 将预览嵌入原生资源检查器，覆盖骨骼、混合树、自定义着色器、粒子、音频波形与摄像机栈
- [L7](../openspec/changes/engine-production-workflows/tasks.md#L7) 1.5 完成资源导入依赖、预制体覆盖、撤销重做、时间线、扩展 SDK 版本兼容和崩溃恢复矩阵
- [L11](../openspec/changes/engine-production-workflows/tasks.md#L11) 1.8 在私有 GUI 中完成可视化面板编辑、跨屏拖放、文本输入法、键盘焦点、辅助技术及高 DPI 验收
- [L14](../openspec/changes/engine-production-workflows/tasks.md#L14) 1.10 验收音频导入配置、设备播放、异常释放和跨平台导出一致性
- [L17](../openspec/changes/engine-production-workflows/tasks.md#L17) 1.12 补齐工具窗口分离与跨显示器拖放，覆盖不同 DPI、显示器移除、失焦与恢复
- [L29](../openspec/changes/engine-production-workflows/tasks.md#L29) 2.5 验证 GPU 动画直接绘制、纹理图集、裁剪、变形和跨设备性能
- [L30](../openspec/changes/engine-production-workflows/tasks.md#L30) 2.6 在工程设置和玩家启动中接入持久选择，覆盖编辑器预览与构建目标
- [L36](../openspec/changes/engine-production-workflows/tasks.md#L36) 3.3 Windows、浏览器、移动设备各自验收真实录放、回声消除、降噪、自动增益和漂移补偿
- [L37](../openspec/changes/engine-production-workflows/tasks.md#L37) 3.4 对接联机语音的设备选择、编解码、连接授权与网络传输，验证多人端到端延时和丢包恢复
- [L38](../openspec/changes/engine-production-workflows/tasks.md#L38) 3.5 编辑器双实例验证同步修订、断线重连、快照及配置热更的一致性
- [L39](../openspec/changes/engine-production-workflows/tasks.md#L39) 3.6 Windows 设备热插拔、多硬件并发与回退测试，当前开发机没有输入设备
- [L43](../openspec/changes/engine-production-workflows/tasks.md#L43) 3.9 将多人语音状态、各轨电平、设备错误及网络队列诊断接入原生编辑器和无窗口采样
- [L44](../openspec/changes/engine-production-workflows/tasks.md#L44) 3.10 验证两个不同输入设备同时采集，分别用于玩法触发和语音通话。单路拔出、重连或撤销权限时另一路持续工作
- [L45](../openspec/changes/engine-production-workflows/tasks.md#L45) 3.11 验证 BGM、多个音效、重叠配音、队友语音的分轨独奏、静音、侧链压低、输出设备切换与总线削波统计
- [L46](../openspec/changes/engine-production-workflows/tasks.md#L46) 3.12 开展长时间双工压测，记录缓冲下溢、掉帧、漂移、回声、处理耗时分位数、句柄和内存增长，复验静音和关闭后无残留采样
- [L49](../openspec/changes/engine-production-workflows/tasks.md#L49) 3.14 将玩家的设备错误计数与会话快照送入运行中编辑器，支持断开检测和数据过期提示，实测硬件输入
- [L56](../openspec/changes/engine-production-workflows/tasks.md#L56) 4.2 建立 2D 通关、2.5D、3D 与开放世界代表性工程的可重复基准，测量 GPU、CPU、峰值内存、分配和 p95/p99
- [L57](../openspec/changes/engine-production-workflows/tasks.md#L57) 4.3 覆盖物理查询、寻路、LOD、遮挡、异步资源 I/O、后台流送和设备恢复
- [L58](../openspec/changes/engine-production-workflows/tasks.md#L58) 4.4 验证 Headless 增量构建、失败诊断、批处理重试、视觉差异定位和运行时回滚
- [L59](../openspec/changes/engine-production-workflows/tasks.md#L59) 4.5 持续检查进程上限、超时回收与磁盘预算，完成长时间实机稳定性验证
- [L64](../openspec/changes/engine-production-workflows/tasks.md#L64) 5.2 在同一个项目验证 2D 到 3D 再回到 2D 的完整变更，保留引用、配置、角色控制、资源预算与历史验收证据
- [L65](../openspec/changes/engine-production-workflows/tasks.md#L65) 5.3 用不同模型的实际作业验证并行交付、超时重派、交接核查、预算与审计，统计最小响应、完整响应和失败恢复成本

### engine / live-game-settings

- [L10](../openspec/changes/live-game-settings/tasks.md#L10) 2.5 Xcode archive and signed physical Apple device.

### engine / live-particle-settings

- [L9](../openspec/changes/live-particle-settings/tasks.md#L9) 2.5 Verify signed Metal device rendering.

### engine / material-layers

- [L5](../openspec/changes/material-layers/tasks.md#L5) 1.3 Build and run on signed Apple device.

### engine / mini-game-export

- [L9](../openspec/changes/mini-game-export/tasks.md#L9) 2.3 Confirm IDE/device behavior separately; no upload.

### engine / minigame-runtime

- [L9](../openspec/changes/minigame-runtime/tasks.md#L9) 2.4 Verify each platform in its official IDE and on a real device.

### engine / mobile-player-particles

- [L6](../openspec/changes/mobile-player-particles/tasks.md#L6) 1.5 Build, sign and verify on an Apple device with Metal readback.

### engine / native-gameplay-reload

- [L10](../openspec/changes/native-gameplay-reload/tasks.md#L10) 3.2 Review cross-platform scope before archive.

### engine / native-minigame-webgpu

- [L8](../openspec/changes/native-minigame-webgpu/tasks.md#L8) 2.3 Verify each platform developer tool and device separately.

### engine / native-mobile-post

- [L7](../openspec/changes/native-mobile-post/tasks.md#L7) 1.6 Validate Metal through Xcode and native iOS execution

### engine / native-players

- [L8](../openspec/changes/native-players/tasks.md#L8) 1.6 Compile with Xcode, sign an iOS archive and validate it on device
- [L15](../openspec/changes/native-players/tasks.md#L15) 2.4 Verify each installed host against a real HTTPS origin, offline relaunch and key rotation
- [L16](../openspec/changes/native-players/tasks.md#L16) 2.5 Multi-bundle dependencies, resumable downloads, cache budget, staged rollout and rollback — BPK2 named packages and optional groups tested on Windows, MuMu and Edge (see asset-graph). Apple device verification still pending.
- [L17](../openspec/changes/native-players/tasks.md#L17) 2.6 Extend hot reload beyond the BE3 detail map to general texture sets and scripts with explicit state migration and platform restrictions. Bounded planar arrays verified on Windows, MuMu and Edge (material-layers); scene behavior tables preserve active ID, age and phase (player-behavior). General shaders and arbitrary script state migration remain open.
- [L23](../openspec/changes/native-players/tasks.md#L23) 3.3 Production signing, representative games and sustained GPU/memory measurements, ARM64 device coverage and release review
- [L46](../openspec/changes/native-players/tasks.md#L46) 5.7 Run archive checks and BE4 update tests on macOS / a signed physical iOS device. Windows ZIP validation alone is not sufficient.

### engine / official-templates

- [L11](../openspec/changes/official-templates/tasks.md#L11) 2.3 Additional editor suites, full Apple platform verification and formal release review.

### engine / optional-media-components

- [L8](../openspec/changes/optional-media-components/tasks.md#L8) 2.1 Integrate visual component inspectors and scene persistence across supported players.
- [L9](../openspec/changes/optional-media-components/tasks.md#L9) 2.2 Qualify high-resolution video presentation, A/V sync and mobile, web and device codecs.

### engine / player-behavior

- [L5](../openspec/changes/player-behavior/tasks.md#L5) 1.3 Apple build, sign and execute on hardware.

### engine / player-gamepads

- [L6](../openspec/changes/player-gamepads/tasks.md#L6) 1.5 Run Apple builds on device and test controller handling
- [L7](../openspec/changes/player-gamepads/tasks.md#L7) 1.6 Verify physical controllers, hotplug and focus across targets

### engine / project-gamepad-bindings

- [L7](../openspec/changes/project-gamepad-bindings/tasks.md#L7) 2.3 Verify physical controller and Apple device input.

### engine / project-gameplay

- [L8](../openspec/changes/project-gameplay/tasks.md#L8) 1.6 Apple archive, sign and run on iOS device.

### engine / project-identity

- [L9](../openspec/changes/project-identity/tasks.md#L9) 2.5 Validate Xcode archives and physical iOS side-by-side installation.

### engine / project-main-scene

- [L4](../openspec/changes/project-main-scene/tasks.md#L4) 1.3 Verify variant builds and actual device startup on every platform

### engine / project-signed-updates

- [L9](../openspec/changes/project-signed-updates/tasks.md#L9) 2.5 Compile and run on Apple device.

### engine / project-vendored-framework

- [L9](../openspec/changes/project-vendored-framework/tasks.md#L9) 2.5 Run on signed iOS hardware.

### engine / regional-audit-assets

- [L8](../openspec/changes/regional-audit-assets/tasks.md#L8) 2.1 Verify complete project-specific art sets and dependency references on target devices for each storefront.

### engine / runtime-frame-budget

- [L5](../openspec/changes/runtime-frame-budget/tasks.md#L5) 1.4 Measure Apple GPU games on physical devices.

### engine / sprite-gameplay

- [L9](../openspec/changes/sprite-gameplay/tasks.md#L9) 2.5 Xcode build and iOS device run.

### engine / static-models

- [L12](../openspec/changes/static-models/tasks.md#L12) 2.4 Root: Xcode build, signing and on-device Metal verification.

### engine / streaming-assets-and-player-targets

- [L10](../openspec/changes/streaming-assets-and-player-targets/tasks.md#L10) 2.1 Validate iOS Swift and Metal on Xcode, macOS player and Android device decoding.
- [L11](../openspec/changes/streaming-assets-and-player-targets/tasks.md#L11) 2.2 Exercise WeChat DevTools and a documented native Metal provider where available.
- [L12](../openspec/changes/streaming-assets-and-player-targets/tasks.md#L12) 2.3 Integrate and test the trusted Wang publisher host, external key distribution and signed bundle release policy on each player.
- [L13](../openspec/changes/streaming-assets-and-player-targets/tasks.md#L13) 2.4 Add mesh simplification and alpha-capable texture cooking with target-device quality budgets.

### engine / studio-production-tools

- [L7](../openspec/changes/studio-production-tools/tasks.md#L7) 1.5 实机 Edge 窗口、授权目录、长时间多窗口协作及媒体压力验证
- [L8](../openspec/changes/studio-production-tools/tasks.md#L8) 1.6 跨主机身份、审计、多分片恢复和不同模型服务的真实并行验证
- [L19](../openspec/changes/studio-production-tools/tasks.md#L19) 2.3 真机弱网、磁盘不足、版本回滚与所有原生平台的更新验证
- [L20](../openspec/changes/studio-production-tools/tasks.md#L20) 2.4 GPU 体积光、时域抗锯齿、色彩管理、跨镜头音画同步和持续实时帧预算验证
- [L25](../openspec/changes/studio-production-tools/tasks.md#L25) 3.2 在 2D 与 3D 模板间迁移场景，验证正交相机、屏幕对齐、分辨率变化、半透明与多指交互
- [L26](../openspec/changes/studio-production-tools/tasks.md#L26) 3.3 在编辑器提供空间 UI 布局操纵、运行前交互预览、性能诊断和无损回滚
- [L30](../openspec/changes/studio-production-tools/tasks.md#L30) 3.7 验证实际多点触控设备、场景内可编辑画布、持久化的业务绑定与 GPU 画质一致性

### engine / unified-editor-workspace

- [L12](../openspec/changes/unified-editor-workspace/tasks.md#L12) 2.3 Build with the supplied private GUI package and capture both real Windows sessions.
- [L13](../openspec/changes/unified-editor-workspace/tasks.md#L13) 2.4 Verify the remote migration before retiring the separate repository.

### engine / verify-wechat-ide

- [L4](../openspec/changes/verify-wechat-ide/tasks.md#L4) 1.3 Confirm authorized AppID with official IDE and device

### engine / windows-distribution-and-asset-libraries

- [L9](../openspec/changes/windows-distribution-and-asset-libraries/tasks.md#L9) 2.1 Exercise extracted ZIP and installed MSI when distribution testing is requested.

## editor (28)

### editor / compact-game-header

- [L4](../editor/openspec/changes/compact-game-header/tasks.md#L4) 1.3 Verify 1920x1080 pixels and native input only when window tests are authorized

### editor / dock-placement-and-history

- [L13](../editor/openspec/changes/dock-placement-and-history/tasks.md#L13) 2.3 Verify real pointer capture, keyboard chords and GPU composition with the private GUI package
- [L14](../editor/openspec/changes/dock-placement-and-history/tasks.md#L14) 2.4 Verify tear-off windows, cross-monitor docking and recovery after a display disconnect
- [L16](../editor/openspec/changes/dock-placement-and-history/tasks.md#L16) 2.6 Verify double-click timing and capture loss on a real editor window with the private GUI package
- [L22](../editor/openspec/changes/dock-placement-and-history/tasks.md#L22) 3.3 Exercise layout scenarios through a visible native editor and compare against the recording host.
- [L29](../editor/openspec/changes/dock-placement-and-history/tasks.md#L29) 4.4 Check capture and native child-window occlusion with the private GUI and a live player.
- [L36](../editor/openspec/changes/dock-placement-and-history/tasks.md#L36) 5.4 Exercise the native open and save dialogs, shell focus, cancellation and player occlusion with the private GUI.
- [L43](../editor/openspec/changes/dock-placement-and-history/tasks.md#L43) 6.4 Verify native pointer capture, modifier transitions and live player overlap using the private GUI.

### editor / editor-production-readiness

- [L9](../editor/openspec/changes/editor-production-readiness/tasks.md#L9) 2.1 Compare equivalent workloads on the same machine with a pinned Unity and CoreCLR installation.
- [L10](../editor/openspec/changes/editor-production-readiness/tasks.md#L10) 2.2 Exercise long sessions, forced interruption and real project recovery under disk and memory pressure.

### editor / game-view-and-asset-identity

- [L6](../editor/openspec/changes/game-view-and-asset-identity/tasks.md#L6) 1.5 Reconfirm final composited window pixels: initial solo/duo passed, final HWND readbacks are solid white despite successful build, WGL probe and controls.

### editor / inspector-audio-clip

- [L12](../editor/openspec/changes/inspector-audio-clip/tasks.md#L12) 2.4 Verify the private GUI with native fonts, pointer capture, keyboard focus, dock changes and display scaling
- [L13](../editor/openspec/changes/inspector-audio-clip/tasks.md#L13) 2.5 Verify audible playback and forced driver errors on Windows hardware including disconnection, focus loss, looping, pause and close
- [L17](../editor/openspec/changes/inspector-audio-clip/tasks.md#L17) 3.1 Add non-destructive mono conversion, normalization and sample rate overrides with undo and source preservation
- [L18](../editor/openspec/changes/inspector-audio-clip/tasks.md#L18) 3.2 Support platform-specific import settings, codec selection, loading strategy and size reporting
- [L19](../editor/openspec/changes/inspector-audio-clip/tasks.md#L19) 3.3 Compare editor audition with exported audio on Windows, Web and mobile targets using the same import profile

### editor / inspector-component-actions

- [L12](../editor/openspec/changes/inspector-component-actions/tasks.md#L12) 3.3 Verify real pointer capture, Escape, focus loss, stale scene cancellation, Tab and Material remove/undo in the native editor.

### editor / inspector-field-rules

- [L5](../editor/openspec/changes/inspector-field-rules/tasks.md#L5) 1.4 Verify Full HD native Inspector behavior

### editor / inspector-model-animation

- [L7](../editor/openspec/changes/inspector-model-animation/tasks.md#L7) 1.5 Verify private GUI capture, fonts, desktop performance, native scene interaction and GPU fidelity.

### editor / material-inspector

- [L7](../editor/openspec/changes/material-inspector/tasks.md#L7) 1.6 Additional foreground regression: hierarchy drag and Scene multi-select at Full HD.

### editor / project-browser

- [L11](../editor/openspec/changes/project-browser/tasks.md#L11) 2.3 Verify font metrics and clipboard input in the native editor with the private GUI package.

### editor / project-view-tools

- [L5](../editor/openspec/changes/project-view-tools/tasks.md#L5) 1.4 Check physical 1920x1080 native frames and interaction when window tests are allowed

### editor / scene-tool-overlays

- [L4](../editor/openspec/changes/scene-tool-overlays/tasks.md#L4) 1.3 Verify Full HD native pixels and pointer behavior

### editor / scoped-component-themes

- [L6](../editor/openspec/changes/scoped-component-themes/tasks.md#L6) 1.4 Compare window input, fonts and pixels with the private GUI on a desktop.
- [L20](../editor/openspec/changes/scoped-component-themes/tasks.md#L20) 3.5 Confirm pointer capture loss, resizing across monitors and native font clipping with the private GUI.

### editor / tool-tab-groups

- [L12](../editor/openspec/changes/tool-tab-groups/tasks.md#L12) 2.3 使用私有 GUI 验证原生字体、真实捕获丢失、嵌入玩家、切屏及最大化恢复

### editor / visual-panel-designer

- [L12](../editor/openspec/changes/visual-panel-designer/tasks.md#L12) 2.3 Verify the private GUI desktop build, native text input, capture loss, high DPI and window close with unsaved edits.

### editor / windows-post-volume

- [L4](../editor/openspec/changes/windows-post-volume/tasks.md#L4) 1.3 Verify foreground slider release through the native editor window. The OS denied foreground activation; the cancellation test does not cover release.
