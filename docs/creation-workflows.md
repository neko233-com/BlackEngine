# 创作、预览与自动化

## 产品原则

第一优先级是让人能顺畅地创作。用户在不开启游戏逻辑的情况下应当能看见对象、检查材质、定位具体动画帧、比较修改前后的效果并撤销操作。切换布局、预览资源、打开诊断面板都不应擅自运行项目代码。

第二优先级是让 Agent 通过 Headless 管道完成相同的工作。新的编辑能力应将可复用状态、命令和渲染逻辑与窗口分开，为同一输入保留可回放的参数、图像及结构化结果。先保证画面质量、行为正确和失败可诊断，再优化上下文开销。日常返回摘要和文件位置，遇到差异时保留能还原问题的原始证据。

## 在本机预览

在仓库根目录运行任意一条命令，打开输出中的 `index.html`。报告不依赖远程服务。保留同目录的 PNG。支持播放、循环、改速、拖动、前后逐帧、查看曲线和复制对应帧命令。点击「叠帧」固定当前画面，拖动时间轴与另一帧对齐。透明度滑块控制参考帧的权重。参数和哈希始终对应当前帧。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 preview animation ./examples/preview/beacon.obj ./examples/preview/hover.clip
pwsh -NoProfile -File ./tools/be.ps1 preview model ./examples/preview/beacon.obj
pwsh -NoProfile -File ./tools/be.ps1 preview material
```

- 动画模式用引擎 Animator 采样根节点的位移和 Y 轴旋转，固定镜头与默认泛光以隔离运动。示例 [hover.clip](../examples/preview/hover.clip) 每行五个十进制整数，按毫秒、X、Y、Z、偏航角排列，以逗号分隔。坐标单位为千分之一，角度为千分之一度，按短弧插值。时间从 0 开始严格递增，至多 4,000 毫秒，2 至 512 个关键帧，最大 32 KiB。末帧后保持姿态。当前只驱动一个刚体，骨骼蒙皮和混合树尚未接入此查看器。
- 模型模式读取不超过 4 MiB 的 OBJ，复制并归一化网格，使用透视相机环绕，按时间线改变视场角和泛光。源文件保持原样。模型和动画预览对不超过 960×540 的画面使用四点超采样。着色样本计数包含超采样及重复着色。
- 材质模式用软件渲染的着色球检查高光、边缘、底色、金属度与粗糙度。当前没有加载用户 GPU Shader，也不保证与目标 GPU 一致。查看器独立于原生资源检查器。

[空间画布](canvas-assets.md)使用独立的视角和命中参数，`cui canvas` 只返回六个字段且不产生预览文件。

模型、动画和材质默认每 250 毫秒采一帧，共 16 帧。输出位于 `build/previews/<摘要>/`。重复运行时，已有文件必须与新结果逐字节一致。临时编译和输入副本由守护脚本回收，输出报告按开发产物保留。

## 命令流与结果

```powershell
pwsh -NoProfile -File ./tools/be.ps1 cui material seek=0 capture step=1000 roughness=20 color=93caff capture
pwsh -NoProfile -File ./tools/be.ps1 cui animation ./examples/preview/beacon.obj ./examples/preview/hover.clip seek=1000 capture seek=0 capture
```

每个 `capture` 输出一行 JSON。按顺序执行，最后一条命令未采样时自动补一次。每次最多 256 条命令、48 帧。无效参数会中止，调用方需检查退出码。仅解析下表中的参数，不执行任意代码。

| 参数 | 行为 |
| --- | --- |
| seek、step | 绝对定位、向前推进，单位为毫秒，范围 0–4000，前进止于末端 |
| fov | 视场角 25–85 度 |
| bloom、saturation | 泛光强度、饱和度 0–256 |
| auto | 恢复模式默认的视场角和泛光 |
| color | 六位十六进制 RGB |
| roughness、metallic | 材质模式的粗糙度和金属度 0–100 |

`blackengine.preview/1` 记录图像、参数、软件后端和复现命令。用字符串读取 `hash` 防止精度损失。模型和动作的输入摘要分别为 `sourceSha256` 和 `clipSha256`。查看器报告内的命令可能包含本机资源绝对路径，分享前请检查。Agent 应把命令当作展示文本，用参数数组和白名单生成调用。

## 工作区调试

[工作区](unified-editor.md) 中按 F8 可查看实时诊断。离线回放在临时 2D、3D 工程上执行真实的命中检测和编辑器事件处理，不启动游戏。使用尚不存在的目录保存证据。

```powershell
pwsh -NoProfile -File ./editor/tools/test-editor-contract.ps1 -Matrix -TraceDir build/replay-001
pwsh -NoProfile -File ./editor/tools/render-ui-frame.ps1 -Trace build/replay-001/debug.tsv -Output build/replay-001/debug.png -ContractFonts
```

每种尺寸包含 `demo2d.jsonl`、`demo3d.jsonl` 及分帧的绘制和命中记录。快照取自各自场景操作结束时，默认尺寸为 1920×1080。测试不会写入系统剪贴板。该入口不连接外部运行中的编辑器。

带自定义工具组的 `blackengine.debug/1` 快照会提供 `toolGroups`。例如 `{"Dock":"Project","Dock1":"Console"}` 表示两个同时可见的工具。按名称从 `panels` 取位置，单位为客户区像素。合并后组号可能跳号，不要按数字递增猜测下一组。键盘焦点单独读取 `pane`。切换布局后重新取快照。

| 回放帧 | 检查方式 |
| --- | --- |
| `groups` | 在 3D 工程检查 Project 和 Console 的两个搜索框、下方独立的 Console 分隔条 |
| `grouped` | 查看项目扩展能否切换焦点到同屏 Console |
| `tools` | 在 2D 工程检查 Project、Console 和扩展三组的独立菜单 |
| `meters` | 对照 [F8 音频时间轴](../editor/docs/audio-monitor.md) 与 `demo3d.jsonl` 的 audioSnapshot、audioBlocks 和 audioTimeMs |
| `noaudio` | 检查没有离线报告时的 2D 工程空状态 |

## 验收范围

小场景以 [2D 和 3D 可编辑模板](projects.md) 进行输入、选中、画面和保存验证。[2.5D](billboards.md) 要验证图集、像素对齐和几何体遮挡。[世界分块](world-streaming.md) 用小规模合成输入验证长距离移动、预算、卸载与确定性。生产项目仍需在目标硬件测量实际 I/O、峰值内存、长帧、GPU 和联机一致性。

## 在检查器中检查模型与根节点动画

将 `examples/preview/beacon.obj` 与 `examples/preview/hover.clip` 的副本放在同一项目的 assets 目录，将后者命名为 `beacon.clip`。搜索 `t:obj beacon`，在检查器中选择光照、线框或法线，并拖动时间轴。无需启动玩家。操作、限制和无窗口验收见[模型检查器](../editor/docs/mesh-inspector.md)。

## 制作管理与审核

从 [blackengine-PM](../pm/README.md) 打开排期。策划填写数据的来源和消耗，美术和音频关联素材，前后端与测试维护实现范围和验收证据。遇到 2D 与 3D 互转或砍掉内容时，先记录改版，再复查受影响的下游。Agent 通过 [按需查询](../pm/docs/query.md) 读写，不解析网页。项目内部资料的构建隔离见[发布边界](production-metadata.md)。

在游戏场景中通过[世界画布](world-canvas.md)复用 2D 布局和事件。镜头用[绝对时间轨](cinematic.md)复验关键帧，帧预算用连续帧基准测量。Web 发行版可按[边玩边下](play-while-downloading.md)配置后台预取。
