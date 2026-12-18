# 无窗口验证

文档存储与冲突用 `tests/document_storage.ps1`，草稿中断、重启、回读和多写者用 `tests/recovery_storage.ps1`。两者只操作临时工程。另有两个窗口测试 `tests/recovery_window.ps1` 和 `tests/browser.ps1`，均须本人明确授权前台后在交互终端添加 `-AllowForeground` 并确认当次运行。原生整窗计时另见[性能测量](editor-bench.md)。

从 `editor/` 运行，只使用已审查的本地源码和 Wang CLI。默认按仓库的 `Get-Wang` 解析编译器，可通过 `WANG_EXE` 或 `-Wang` 指定。日常验证只选受改动影响的单元。

```powershell
pwsh -NoProfile -File tools/verify-headless.ps1 -Only 'tab_strip:drag_scroll'
pwsh -NoProfile -File tools/verify-headless.ps1 -Only 'tab_strip,docktree:group_merge'
```

`-Only` 接受逗号分隔的已审核文件名，省略 `tests/` 和 `.test.wang`。每次最多 16 个文件，每个文件限一次，在冒号后可指定测试函数名子串，只用 ASCII 字母、数字和下划线。首例只测标签拖动滚动，次例运行标签条文件和停靠树的分组合并用例。不接受路径、通配符、空项、未审核文件和无匹配的筛选条件。独立纯单元不启动原生 GUI，无法证明窗口行为。

无参数时保留 Scene、透视镜头和 Game 镜头三个单元文件。只有用户明确要求全量时才用 `-Full`，不能与 `-Only` 并用。全量检查 `tests/` 下的已审查 `*.test.wang`，清单改变则停止。新增文件时先检查测试及其依赖没有 GUI、弹窗、外部进程、输入或真实工程副作用，再维护脚本的 `$approved`。脚本会拦截常见窗口调用和工程构建钩子，只适用于可信代码。

脚本调用 `wang test --strict --quiet` 的解释器和原生后端。标准输出为单行 JSON，`ms` 是脚本用时，`-Only` 共享一次守护进程，临时配置在退出时释放，`logs` 为空，先检查退出码、`ok` 和错误摘要。其他模式的 `logs` 指向独立的 `build/headless-…/`。任一后端无结果、失败、跳过、不支持或两端计数不一致均不能算通过。

## 音频素材和索引预算

在仓库根目录运行 `pwsh -NoProfile -File ./editor/tools/test-editor-contract.ps1 -WaveBudget` 验证 32 MiB 素材上限。加入 `-Matrix` 可以检查两个临时工程内选取 WAV、缩放、反向拖动、键盘逐帧调整、取消以及切换文件。此测试使用合成信号和录制后端。详见[音频检查器](audio-inspector.md)。

## 原尺寸英文 UI 回放

使用支持扩展 COFF 计数的 Wang CLI。按[启动说明](../../docs/unified-editor.md#启动)准备锁定的 GUI 包，从 `editor/` 运行以下命令。录制宿主仅在临时清单中改写 GUI 路径。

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
