# Tidal Garden  ·  海底花园

一只[原创鳐鱼](src/TideRay.wang)在透过水面的光束中振翅，海草随水流摆动，岩架遮住后方的贝壳。示例从同一套场景数据生成交互画面和可比较的离屏帧。无需下载角色、动作或贴图。

## 运行

在引擎仓根或含 `reef` 应用的桌面目录使用 pwsh 7.7+。源码版需要本机 Wang 编译器及已准备好的锁定 GUI 依赖。Full 桌面版使用校验过的预编译程序。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 demo reef check
pwsh -NoProfile -File ./tools/be.ps1 demo reef play
pwsh -NoProfile -File ./tools/be.ps1 demo reef proof
```

| 模式 | 用途 |
| --- | --- |
| `check` | 默认模式。编译渲染计划，检查骨骼、贴图、翼尖运动、光照、植被与气泡。无窗口，不创建 GPU 证据。 |
| `play` | 原生窗口。O 切换视角，N 切换日夜，P 开关空间和时间滤波，V 显隐海草，空格暂停，Esc 退出。改变窗口尺寸时按实际客户区重建目标。 |
| `proof` | 固定 1920×1080，使用原生图形后端和独立的最终颜色附件。结果 JSON 的 `pictures` 给出三张 PNG 路径，`report` 包含读回差异、CRC 和资源统计。 |

`proof` 与 `play` 均需要受支持的图形上下文。验收会读回像素，并额外执行对照帧，不能用于测交互帧率。

## 调整渲染

把以下内容保存为工作目录下的 `reef.json`，用 `pwsh -NoProfile -File ./tools/be.ps1 demo reef check reef.json` 验证。把 `check` 换成 `play` 可观察修改。CLI 接受不超过 64 KiB 的本地常规 JSON 文件，启动时读一次。

```json
{
  "format": "blackengine.srp/1",
  "textures": [
    {"name":"previous","format":"rgba16f","import":true},
    {"name":"world","format":"rgba16f"},
    {"name":"flow","format":"rgba16f"},
    {"name":"resolved","format":"rgba16f"}
  ],
  "passes": [
    {"name":"Output","kind":"Display","effect":true,"reads":["resolved"],"params":[1.02]},
    {"name":"Resolve","kind":"SpatialTemporal","reads":["world","previous","flow"],"writes":["resolved"],"params":[0.35,0.58,0.015]},
    {"name":"Grotto","kind":"Reef","writes":["world","flow"]}
  ]
}
```

[Garden.wang](src/Garden.wang) 在通用 [SRP](../../packages/BlackEngine-SRP/README.md) 校验后检查三个活动操作、端口顺序、全尺寸 RGBA16F 目标和参数范围。输入按逆序声明，[RenderGraph](../../packages/BlackEngine-RenderGraph/README.md) 仍按以下顺序执行。

1. `Grotto` 同时写入 `world` 的线性 RGB 与归一化深度、`flow` 的有符号 UV 位移和上一姿态投影深度。静态岩架先写深度，两个贝壳分别做[遮挡查询](../../packages/BlackEngine-Occlusion/README.md)。鳐鱼使用前后两份骨骼姿态。海床使用[海草带状网格](../../packages/BlackEngine-Vegetation/README.md)，[光照探针](../../packages/BlackEngine-APV/README.md) 提供左右两处采样。
2. `Resolve` 的三个参数依次为空间强度、历史权重、归一化深度容差，范围均为 0 到 1。将第二项设为 0 可单独观察空间滤波。参见 [PostFX](../../packages/BlackEngine-PostFX/README.md)。
3. `Output` 使用 0.1 到 4.0 的曝光参数输出画面。成功绘制后，若历史待提交，则交换 `resolved` 与 `previous` 的纹理句柄并提交历史。

## M4 离屏验收

以下数字来自 macOS Apple M4 上的默认场景，分辨率 1920×1080。仅记录该次运行，未将这些 CRC 设为跨设备标准。[Capture](../ChronoArena/src/Capture.wang) 将最终表面读回为顶行起的 RGBA8，alpha 置 255，按像素计算 CRC32。读回值与压缩 PNG 文件摘要不同。

| 输出 | 状态 | CRC32 |
| --- | --- | ---: |
| `TidalGarden-HD.png` | 初始姿态，已启用遮挡剔除，空间和时间强度为零 | 1314952685 |
| `TidalGarden-Wing-HD.png` | 翼部姿态 0.75 秒，滤波关闭 | 1773944022 |
| `TidalGarden-Resolved-HD.png` | 先建立历史，再推进至 0.033333 秒并启用重投影 | 331827225 |

[Player](src/Player.wang) 逐项改变条件，[Probe](src/Probe.wang) 将任一 RGB 通道不同的像素计入 `pixels_changed`。

| 对照 | 结果 |
| --- | --- |
| 初始遮挡剔除与完整绘制，转镜头后与同视角完整绘制，3 秒姿态与起始姿态 | 三次均相差 0 像素。3 秒对照只推进骨骼姿态。 |
| 用相同前帧重建历史，比较有运动场与无运动场 | `reprojection` 相差 366406 像素 |
| 同一当前帧，比较复用历史与重置历史 | `temporal` 相差 781342 像素 |
| 运动图中心 1440×720 区域按线性索引每 17 个像素采一次 | 仅计 B 通道深度在 (0,1] 的样本。水平与垂直位移绝对值之和超过 0.25 像素的样本，静止为 0，振翅为 23045 |
| 独立线性 HDR 校准块 | 色调映射前浮点读回红 1.5、蓝 2.5，证明亮部可超过 1 |
| 图池与历史 | 3 个瞬时目标 49766400 字节，另加 1 个历史共 66355200 字节。创建 4 次，删除 4 次，结束时租用数 0。图池拷贝 0 次，句柄交换 7 次，其中校准往返 2 次。 |
| 遮挡 | 整组累计省去 10 次贝壳材质绘制，仍执行代理查询 |

颜色目标字节数不含深度缓冲、最终 RGBA8 验收表面、模型贴图或驱动开销。删除计数只说明调用了资源释放接口。两组重投影差异证明输入影响输出，尚未量化残影或视觉改善程度。离屏结果不证明实际屏幕刷新率、持续帧时间、显示器 HDR 或其他操作系统的表现。
