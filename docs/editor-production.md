# 编辑器生产验证与差距

## 编辑器入口与编译器

macOS arm64 上的本轮检查使用[源码树默认 Release](fast-dev.md#选择-wang-编译器)，SHA-256 为 `DDB5D058041CF9B4A0AD36F05790B3DF0F9F921CE8D64C1FB5475DEB7E77829F`。[编辑器依赖锁](../editor/wang.lock)固定 `wang-gui v0.4.0`，提交为 `d5f037eefcd5cc2ed35bdf85750c167936e8bda3`。该摘要用于复现实测，后续升级须记录新值。

| 检查 | 证据 | 范围 |
| --- | --- | --- |
| 主入口所有权 | `src/main.wang --ownership` 通过，210 个模块、5,289 个函数、486 个结构，0 条所有权诊断 | 覆盖当前编辑器入口可达的引擎、GUI 与内置依赖。未执行编辑器全量测试 |
| 桌面 Full 暂存 | [本地验收脚本](../tools/test-desktop-ready.ps1)在临时目录暂存 122 个文件、8 个应用。消费端 PATH 指向空目录，连续两次 `be editor startup-check` 共 1,693 ms，首次创建 Demo3D 工程，第二次复用 | 此处 Full 指[桌面分发配置](desktop-distribution.md)。未安装到用户目录，未计交互窗口首帧 |
| 离线工具链与图形 | `be setup --offline --jobs 2` 与 `be setup --offline --verify` 合计 373 ms，编译器摘要与暂存时相同。外部编译器路径未覆盖安装版。独立的 `be doctor --context` 返回 `rgba8` | 完成无窗口上下文读回。界面输入、前台渲染和长时稳定性另验 |

早期 macOS 诊断记录有 4,602 条，包含 4,378 条借入写入、168 条借入值逃逸和 56 条移动后使用。上一版主入口已在 209 个模块、5,243 个函数上清零。当前入口的模块数与编译器均有变化，以上两组数值分别留档。面板通过 `TakeRepaint()` 交给 [Workspace](../editor/src/Workspace.wang) 请求重绘，窗口管理器自行处理 `BlockInput`。迁移过程见[所有权变更记录](../openspec/changes/editor-wang-ownership/design.md)。

### 定向复验

在已备好锁定 GUI 的源码树中，从仓库根目录进入 pwsh 7.7+，按需执行主入口检查或 [Host 参数测试](../editor/tests/Host.test.wang)。

```powershell
. ./scripts/guard.ps1
. ./tools/resolve-gui.ps1
$wang = Get-Wang
$null = Get-BeGuiRoot
Push-Location ./editor
try {
    Invoke-BeProcess $wang @('check','src/main.wang','--ownership') 120 -SlotWaitSeconds 30
    Invoke-BeProcess $wang @('test','tests/Host.test.wang','--strict','AssetRefactor') 90 -SlotWaitSeconds 30
    Invoke-BeProcess $wang @('test','tests/Host.test.wang','--strict','--native','AssetRefactor') 90 -SlotWaitSeconds 30
} finally {
    Pop-Location
}
```

此前在 macOS 上，Host 的四个参数用例在 VM、native 各通过 4 项。Project 面板提交完整的工程相对路径，[Host.AssetRefactorPaths](../editor/src/Host.wang) 核对源、目标和 `.meta` 预算后，F2 仅向脚本传同目录的新文件名，移动操作传完整目标路径。测试覆盖中文、空格、深目录、仅改变大小写和非法目标。未模拟物理按键。编辑器启动外部脚本目前只接通 Windows，实际 Windows 窗口与脚本联动仍待验。macOS 和 Linux 可使用[资产命令行](windows-long-paths.md#编辑器重命名与移动)。

## 历史验证

2026-12-18 的记录覆盖 Windows x64、Wang native AOT、当时锁定的 wang-gui v0.2.0 和临时 2D / 3D 项目。以下数据不足以证明完整的生产可用性。

2026-12-19 Linux x64 补充：资源索引/导入队列模块在 VM（解释器）、`--native` AOT 测试宿主与独立 `build-bin` AOT 三种模式过测（`AssetIndex.test.wang` 6/6、`ImportQueue.test.wang` 5/5、`AssetIndexStress.test.wang` 1/1）。队列路径已按大小写与反斜杠/正斜杠归一化，与索引口径一致。整窗 UI、长时编辑与真实工程导入仍未覆盖。

2026-12-20 后续：新增 `editor/src/LibraryIndex.wang` 持久化目录层，`Production --inspect library` 的 JSON 增加 `index` 摘要，Workspace 在 Project 面板可见时把浏览行增量送入 AssetIndex/ImportQueue 并显示 `Assets indexed N`；Linux 原子索引文件写入/重启加载实测通过（3 entries persisted，reload revision=3）。同时修复 `Host.CreateExclusive` 在 Linux 误用 macOS open flags 导致无法创建临时文件的问题。`editor/tests/LibraryIndex.test.wang` VM/native 3/3。Windows 整窗长时压力仍需实机验证。

## 可以立即使用

- [本机恢复与文档冲突](../editor/docs/document-history.md)。检查工程根、清单、标题和场景，在内存中撤销与重做。编辑器独立维护两份文档草稿。
- [层级导航](../editor/docs/hierarchy-bench.md)和[文件浏览](../editor/docs/browser-scale.md)。层级索引按文档重建，连续输入查询时只重查先前命中项。单击媒体仅选中，双击或 Enter 才打开。
- [区域资源审核](asset-audit.md)。默认为关。支持按地区、渠道选取替代文件、校验图集页和生成清单。
- [Text Animation Component](../packages/text-animation/README.md)、[相机帧与图片遮罩](../packages/image-view/README.md)、[视频](../packages/video/README.md)。这些是按需引用的官方 Wang 库。程序可以把视频 front 或相机 front 交给同一个 Image View。默认项目不承担解码和帧缓冲开销。

## 本机性能

| 范围 | 改动前 | 本次 | 如何复验 |
| --- | ---: | ---: | --- |
| 已解码 4096 行，512 次定位选择 | 28.182 ms | 0.617 ms | [同进程五轮中位数](../editor/docs/hierarchy-bench.md) |
| 同上，16 次逐字查询 | 362.010 ms | 3.271 ms | 冷启动另需绑定 4.827 ms 和首次搜索 24.584 ms |
| 同上，4 轮折叠与展开 | 8.162 ms | 0.637 ms | 不包含 JSON 解析 |
| 4000 个小文件，64 次筛选 | 853 ms | 99 ms | [临时磁盘目录](../editor/docs/browser-scale.md) |
| 同上，完成首批全部大小统计 | 9989 ms | 4403 ms | 分帧调度前的紧密循环，不含大文件内容读取 |

[原生整窗测量](../editor/docs/editor-bench.md)使用 RTX 2080 SUPER、1920×1080、demo3d gameplay 的 47 个节点。从打开工程到首次绘制 843.426 ms，不含进程启动与编译。预热 20 帧后 100 次固定重绘，tick 和 draw 合计 p50 为 16.404 ms，p95 为 19.006 ms，p99 为 19.978 ms。没有输入分派、900 ms 定期检查或玩家运行。驱动等待可能计入绘制，不能据此承诺稳定 60 FPS。

**工作集增长已有归因；StudioView 绘制期字符串分配已消除，真实 WGL 长跑复测未完成。** WGL 样本从 277.77 增至 443.91 MiB，句柄保持 364；录制后端从 121.50 增至 174.71 MiB（+53.21 MB / 100 帧，约 545 KB/帧，句柄 183 不变）。2026-12-18 用临时探针按阶段拆分：Tick 约 13 KB/帧；Draw 约 515 KB/帧，其中游戏视口约 75、场景视口再加约 110、停靠面板与层级约 230、Inspector 约 100 KB/帧，随每帧命中区与动态字符串数量近似线性。微探针证实 Wang AOT 下丢弃的字符串拼接不回收（`"node"+ToString(i)` 丢弃 20000 次增长约 4.46 MB，约 223 B/个；压入 List 再 Clear 每次约 295 B），与 wang 文档记录的 WangStr 尚无引用计数/arena 一致。2026-12-25 落地 `src/editor/LabelCache.wang`（槽位 + 整数签名缓存）与 `InspectorNumericSig`/`InspectorTrimmedValueText`，`StudioView` 的 12 个 Inspector 字段、实体行、三角面数、缩放状态行和 XYZ/RGB 轴标签不再在绘制期构造新字符串；`tests/EditorLabelCache.test.wang` 2/2 VM+native（含首帧 key=0 哨兵冲突回归），Kiri Windows PE32+ Wine 1920×1080 `view.Draw` 连绘 10 帧得 `slots=20 hits=135 misses=15`（首帧 15 次构造，后续 9 帧 0 次）。停靠面板与层级绘制残余动态字符串、真实 WGL 长跑工作集曲线与多次打开关闭工程仍未复验。

## 对标范围

[Unity 6.6 发布说明](https://discussions.unity.com/t/unity-6-6-is-now-available/1735357)将其归类为 Supported Update。选用 [6.7 LTS](https://unity.com/blog/unity-6.7-lts-is-now-available) 作为稳定版本参照，另列 [Unity 7 Preview](https://unity.com/releases/unity-7)。Unity 6.7 对 CoreCLR 的支持处于实验阶段。这里的性能数据全部来自 Wang，未在同机运行等价 Unity 或 CoreCLR 负载。

公平比较要分别固定场景、可见节点、资源冷暖状态、渲染后端、分辨率、呈现模式、硬件和版本，记录打开、增量导入、重新编译、脚本执行、帧延迟分位数、内存和失败恢复。把运行时脚本与编辑器 UI 的比较分开。尚无 C# 程序集、.NET API、托管调试和分析工具的兼容性保证。

## 剩余工作

[完整未勾选条目](production-backlog.md)按项目和来源行列出，含待验证项。下表补充尚未覆盖的功能与外部对标差距。仓库没有 Unity 全部产品和插件的一一对应清单。

| 优先级 | 范围 | 已知缺口或尚需验证 |
| --- | --- | --- |
| P0 | 工程打开与数据安全 | 历史 Windows 记录曾遇到原生 Sys.FsSetRoot 拒绝中文目录。当前编译器仍需单独复验 Windows 中文长根、侧车读写及真实窗口重构。外部程序在保存检查与替换之间写入、断电、满盘、断网盘、多实例合并、工程迁移和整库备份恢复尚未完整验证。 |
| P0 | 长时编辑 | 解决上述工作集增长。历史正文上限每文档 4 MiB / 49 版本。本机草稿已扩到画布/面板设计器（按保存基线校验，打开时自动恢复未保存草稿）与工作区内联未提交输入（文件菜单“恢复未提交输入”）；素材与设备设置草稿窗口尚未接入。 |
| P0 | 大工程 | 场景上限已提到 262144 字符、16384 节点（同时生效，通常先到字符上限；读取/草稿/预览预算 1～2 MiB，撤销历史 4 MiB，读场景与选点深度编码同步扩到 16384）。4096 行基准的首版完整 JSON 负载超时尚未解决；首层目录最多扫描 16384 项，树最多 32768 项，后台搜索最多 2048 个目录与 131072 步。持久增量索引（`editor/src/AssetIndex.wang`）、确定性导入队列（`editor/src/ImportQueue.wang`）、目录接线（`editor/src/LibraryIndex.wang`，Production `--inspect library` + Workspace Project 面板 tick）与缓存失效已落地，含 3000 条增量/分页/搜索/JSON 回环压力测试；仍需分区加载、流送与超大工程整窗 UI 压力测试。 |
| P1 | 窗口和创作 | 副窗上限 8。本轮验证单个 Console 分离、轮询、回停与主上下文恢复。跨显示器混合 DPI、移除屏幕、焦点捕获、原生拖动、IME、无障碍、设备丢失和多窗口并发仍需实机验证。 |
| P1 | 新组件 | 缺场景序列化、Inspector 可视化挂载、预设和跨端联调。文字示例使用 ASCII 字库，复杂塑形和双向排版需宿主。视频缺音轨、字幕、音画同步、网络流及移动和 Web 解码。WGL 同纹理更新已读回，零拷贝相机链路和高分辨率吞吐未验。 |
| P1 | 审核与发行 | 未验证原游戏 SP 私有格式及完整依赖、目标设备产品资源或商店审核。Windows 工具的免安装 ZIP 和 MSI 仍需单独验证解压、安装、升级、修复与卸载。 |
| P1 | 运行时与平台 | 需实测物理查询、寻路、LOD、遮挡、实时语音、设备热插拔、双实例断线恢复、移动和小游戏真机、硬件图形后端及平台签名。 |
| P2 | 工作流与生态 | 未建立 Unity 包与插件兼容、完整导入器生态、多人场景协作和版本冲突可视化、影视动画工具、渲染管线与 XR 等价验收。 |

## 更新待办快照

```powershell
pwsh -NoProfile -File ./tools/be.ps1 goals pending
pwsh -NoProfile -File ./tools/be.ps1 goals report | Set-Content -Encoding utf8NoBOM ./docs/production-backlog.md
```

配置和已验证结论分开维护。当前只跑变更相关测试，不打包、安装、部署或新增 GitHub Actions。
