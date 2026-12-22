# Model Studio 角色预览

用自己的 PMX 或 PMD 检查骨架、材质与动作。预览读取所选文件的临时副本，不向原目录写入 `.meta`，也不把角色加入游戏或发行包。需要导入工程、分配 GUID 或应用到场景时，见[工程导入与编辑器说明](../../docs/mmd-models.md)。

## 先检查，再看画面

在引擎根目录使用 PowerShell 7.7 或更高版本。把下列路径换成本机文件。源码版需要已准备好的锁定 GUI 依赖和本机 Wang。桌面 Full 默认带 `Model` 与 `MmdInspect`，Core 需在制作时选择 `-WithModel`。安装版可通过输出中的 `prebuilt` 确认使用了预编译程序。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 model check './Characters/Actor.pmx'
pwsh -NoProfile -File ./tools/be.ps1 model proof './Characters/Actor.pmx'
pwsh -NoProfile -File ./tools/be.ps1 model play './Characters/Actor.pmx' --motion './Motions/Idle.vmd'
```

三个命令均可显式追加 `--motion FILE.vmd`。模型和动作分别限 64 MiB。如果设置了 `WANG_SANDBOX`，文件、受管暂存区和所需的证据输出目录必须都在授权范围内。

| 命令 | 结果 |
| --- | --- |
| `check` | 不创建窗口或 GPU 上下文。检查几何、纹理解码、每批最多 60 个关节的绘制计划和姿态采样。查看 `report.motion`、`report.missingDiffuse` 和 `report.draws`。 |
| `proof` | 使用 1920 × 1080 原生 GPU 目标，读回固定机位的对照帧。macOS 可离屏，Windows 和 Linux 走窗口。查看 `report.offscreen` 判断本次是否创建窗口，顶层 `headless` 只标识 `check`。 |
| `play` | 打开交互窗口。按 Esc 或关闭窗口退出。 |

## 贴图和动作

`check`、`proof` 和 `play` 共用逐槽解码。`decodeAllocations` 和 `decodeAllocatedBytes` 只统计解码像素平面的申请；`textureStagingPeak` 统计向 GL 提交时的临时空间。`check` 在计时结束前验证全部贴图，`proof` 和 `play` 在 `prepareGpuMs` 内逐张解码并上传。此值包含 CPU 工作，不能单独用来比较 GPU 时间。[同模型实测与复验](../../docs/model-memory.md)。

只提供实际使用的漫反射图。若任一使用中的槽存在编号图，就必须给全套编号图，例如 `Actor.pmx.2.png` 和 `Actor.pmx.0.png`。没有编号图时，模型中的 `textures/face.png` 等标签须与相邻 `textures` 目录下的单层文件名精确匹配。两套来源不混用。缺图、链接、损坏或超预算会导致检查失败。最多 16 张非交错 RGB8 或 RGBA8 PNG，单边不超过 4096，单张最多 16 MiB，整组最多 32 MiB 和 83,886,080 像素。

显式动作优先，绑定失败会报错。未提供动作时不自动查找同名文件。可用 `report.motion` 区分四种状态。

| 值 | 画面与采样 |
| --- | --- |
| `vmd` | 播放绑定的骨骼轨道，交互模式循环，取证使用动作中点。不会叠加程序待机。 |
| `procedural-idle` | 直立 A 姿势的头、颈、上身与双侧上臂、肘、腕可唯一识别，且父链和初始方向匹配。每次从绑定姿势计算双臂下垂、屈肘、呼吸和头部微倾，取证采样第 1 秒。 |
| `procedural` | 仅当存在可用的唯一头部锚点时尝试小幅转头。 |
| `rest` | 保留绑定姿势。 |

只使用引擎自带的着色器。面部和眼部的特殊处理依赖贴图名称，`faceMaps` 与 `detailMaps` 是命中的贴图数。着色器在贴图与材质的透明度乘积低于 0.43 时丢弃像素，没有按深度排序的半透明合成。当前不播放表情、IK、物理、相机或灯光轨道，不执行模型附带效果，不近似 SDEF/QDEF。

## 交互与对照

| 按键 | 操作 |
| --- | --- |
| A / D，R | 左右旋转，开关自动环绕 |
| P，空格 | 切换头部特写，暂停或恢复动作和自动环绕。特写需要头部锚点 |
| T，C，F | 分别切换贴图、风格化着色、空间抗锯齿 |
| 0 | 恢复默认机位、播放和画质开关，不重置播放时间 |

`proof` 的 `pictures` 列出本地 `build/proofs/model-*/` 下的画面。默认保存 `ModelStudio-HD.png`，有动作或头部锚点时另存 `ModelStudio-Rest-HD.png`，有头部锚点时再存 `ModelStudio-Portrait-HD.png`。非必要时只运行 `check`。不要提交或分发第三方角色、贴图、动作、取证图片或包含私有路径与源文件摘要的输出。

`texturePixels`、`posePixels`、`edgePixels` 分别统计关闭贴图、改变姿势、关闭空间抗锯齿相对同机位静息帧的 RGB 变化像素数。无图角色不输出贴图对照。计数可以确认对应处理改变了画面，画面质量仍需另行评价。实际测量及未验项见[本机记录](../../docs/mmd-models.md#model-studio-本机记录)。
