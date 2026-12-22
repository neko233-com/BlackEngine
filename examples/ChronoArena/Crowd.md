# ChronoArena 同屏骨骼批处理

从 BlackEngine 仓根启动，复用本例锁定的 wang-gui 和项目自带的 [Warrior.glb](assets/Warrior.glb)。需要本机 Wang 编译器。首次缺少 GUI 缓存时，运行 `pwsh -NoProfile -File ./tools/prepare-gui.ps1 -Project ./examples/ChronoArena`。已有缓存的构建不会重新下载。

```powershell
pwsh -NoProfile -File ./examples/ChronoArena/crowd.ps1 -Mode check
pwsh -NoProfile -File ./examples/ChronoArena/crowd.ps1 -Mode build
pwsh -NoProfile -File ./examples/ChronoArena/crowd.ps1 -Mode proof
pwsh -NoProfile -File ./examples/ChronoArena/crowd.ps1 -Mode play
```

`check` 运行分组与姿态测试，`build` 编译玩家。全部相关无窗口检查通过后才用 `proof` 读回并计时。日常 `play` 只运行批处理画面，关闭窗口退出，最长十分钟。没有 ARB 或 EXT 索引实例化支持时显式失败。

## 渲染契约

[场景](src/Crowd.wang) 使用原有角色、动画、材质和竞技场。20 列 × 12 排共 240 人，两队各 6 个动作与相位组合，每个组合 20 人。每个角色 29 关节、3,728 三角形，每遍共 894,720 三角形。相同世界位置与朝向同时用于投影阴影和本体。战斗逻辑和 240 个独立 AI 不在本项测试范围。

[引擎分组器](../../src/render/CrowdBatch.wang) 依据调用方给出的稠密整数键保持组内原序。只有网格、材质、采样时间、混合状态和所有共享参数完全一致的实例才能共用姿态。每实例位置和朝向由顶点着色器索引。分组器适用于不透明批次与顺序无关的最小值阴影。半透明对象需要保留深度排序。

[渲染器](../../packages/skinned-mesh/src/SkinnedMeshRenderer.wang) 的 `DrawInstances(slot,count,sampleTexture,minimumBlend)` 复用已上传的顶点、索引、纹理与姿态槽。调用方须提供匹配实例 ID 的自定义着色器，并保证实例数据数量充足。[本例](src/CrowdView.wang) 按 20 个 vec4 的上限分组。逐人模式在相同 shader 上使用原有 `Draw`，两遍总计 480 次角色 draw，分组后 24 次。竞技场和后处理另计。

## 口径

独立发布入口直接从项目资源读取 Warrior.glb，保留同一套动画、静态场地和着色器，省去战斗模块。无窗口实测 60 个样本的 CPU 姿态采样 P95 为 7.072 ms 和 0.356 ms（依次为逐人和分组）。该数据不含绘制。

发布入口在 Apple M4 复验。240 处均可见，逐人和合批的 CRC 同为 3477565989。提交 P95 从 14.060 ms 降至 3.933 ms。整帧 P50 从 19.257 ms 降至 9.043 ms，但 P95 从 24.123 ms 变为 25.023 ms，合批的 present 等待 P95 为 21.480 ms。这是一次短测，不能推断持续刷新率。

原场景历史对照，2026-12-23，macOS Apple M4 在 1920×1080 客户区实测。逐人和分组的 240 处躯干区域均可见，两帧 CRC 同为 3477565989，RGB 像素差异为 0。角色绘制从 480 次减到 24 次，CPU 提交 P95 从 13.923 ms 降至 3.691 ms，整帧 P95 从 19.758 ms 降至 8.286 ms。结论限于该场景和当前设备。见 [性能对照](../../openspec/changes/desktop-crowd-frame-budget/evidence.md)。

- 无窗口核验第 0、17、53 tick 全部角色的骨骼矩阵，逐分量对比 float64 位模式，并检查投影中心。CPU 采样按帧交替测量两条路径，预热 8 帧，每组收集 60 帧。
- 实机验证先读空场、逐人和批处理画面。要求 240 个不重叠的躯干区域均发生变化，逐人和批处理图像的全部 RGB 像素一致。运行后仅将批处理的 1920×1080 PNG 写入 `examples/ChronoArena/build/crowd-240.png`。
- 正常计时每组预热 12 帧，统计 60 帧的相邻 present 返回间隔、CPU 提交和 CPU present 时间。另测 8 帧同步诊断，涵盖提交到 glFinish 返回。所有读回在计时前完成。同步耗时包含 CPU 工作与驱动等待，不能当作 GPU 时间戳或显示器实际刷新率。
