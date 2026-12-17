# 无窗口验证

从 Editor 根目录运行；仅用于已审查的本地源码和 Wang CLI。默认取同级 Wang 的 release CLI，或使用已配置的 `WANG_EXE`。

```powershell
pwsh -NoProfile -File tools/verify-headless.ps1
pwsh -NoProfile -File tools/verify-headless.ps1 -Full
```

默认检查 Scene、透视镜头和 Game 镜头三个单元文件。全量检查 `tests/` 下的已审查 `*.test.wang`，清单改变则停止；新增文件时先检查测试及其依赖没有 GUI、弹窗、外部进程、输入或真实工程副作用，再维护脚本的 `$approved`。脚本会拦截常见窗口调用和工程构建钩子，但不是不可信代码的沙箱。

两种模式都只调用 `wang test --strict` 的解释器和原生后端。标准输出为单行 JSON，`logs` 指向独立的 `build/headless-…/`；先检查退出码和 `ok`，出错时只看对应的 `interpreter.log` 或 `native.log`。任一后端无结果、失败、跳过、不支持或两端计数不一致均不能算通过。

## 音频素材和索引预算

在仓库根目录运行 `pwsh -NoProfile -File ./editor/tools/test-editor-contract.ps1 -WaveBudget` 验证 32 MiB 素材上限。加入 `-Matrix` 可以检查两个临时工程内选取 WAV、缩放、反向拖动、键盘逐帧调整、取消以及切换文件。此测试使用合成信号和录制后端。详见[音频检查器](audio-inspector.md)。

## 原尺寸英文 UI 回放

从 Editor 根目录运行（要求同级 wang-gui、BlackEngine 及支持扩展 COFF 计数的 Wang CLI）：

```powershell
pwsh -NoProfile -File tools/verify-ui-headless.ps1
pwsh -NoProfile -File tools/verify-ui-headless.ps1 -Matrix -Render
```

默认 1920×1080，`-Matrix` 加 2560×1440、3840×2088 客户区。仅 English。若改动动态切换，按需加一次 `-LanguageSwitch`，只在首个配置结束后切换一次，使用临时偏好。标准输出仅一行 JSON；在 logs 下查看各配置的 replay.log、绘制 .tsv、命中 .hits.tsv 和可选 PNG。五个检查点为 split、removed、stats、layout、default。

脚本在一次性目录编译原生回放，不加载用户工程或插件。复用 gui.wang、workspace 绘制和事件分派；替换窗口后端、指针和投影读回。按控件坐标验证焦点、搜索、场景拾取、右键飞行和 WASDQE、历史、拖动取消、材质删除重开、Project 单击、Game 缩放和统计面板、布局切换。1920 档把重开的临时场景送到实际 cook 并检查顶点。只接受固定的可信测试输入，不是安全沙箱。

软件栅格仅验证指定基础网格和界面；不覆盖 GPU 着色、完整深度或轮廓、原生输入捕获、嵌入式玩家或安装后的桌面行为。事件次数不是独立端到端用例数。

## 前台探针不是后台测试

`tests/` 下的 `snapping_ui`、`move_ui`、`marquee_ui`、`multiselect`、`parent_ui`、`layout_ui`、`perf_ui`、`damage_ui`、`rig_ui` 九个 PowerShell 入口默认拒绝启动。前三项共享 `scene_focus.wang`；Spine 拖拽复用 `damage_ui.wang`。这些探针不再请求切换前台，真实拖动仍要求用户手动激活临时窗口。明确授权前台后，用户本人在交互终端给相应命令追加 `-AllowForeground`，按提示确认当次运行。未确认时在构建或创建测试工程前退出。

其他窗口脚本同样不属于本命令，例如 `web_target.ps1` 也会调用 `damage_ui.wang`。先创建再隐藏窗口仍可能干扰桌面，不能作为无窗口检查。原图、GPU、手动拖拽、玩家和安装结果必须另行验证。
