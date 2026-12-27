# 后处理

## 可复用效果

相机调色配置沿用 `be.post/1`。在 Editor 的 **Project Settings → Post Processing** 选择中性、灰度、电影、纯黑和纯白预设，继续调参后保存。预设选择支持撤销。纯黑、纯白预设适用于持续画面效果。

事件驱动的黑白闪由 `src/render/PostComponents.wang` 提供。配置可复用，实例指定触发时间、起效时长、保持时长、衰减时长、强度和缓动。它使用呈现时钟，可以停在任意时刻检查效果。每帧先合并所有有效闪屏，再执行一次颜色叠加。实时调用方可用 `RetireBefore` 显式释放已结束的实例，预览取样会保留历史。现有的 Bloom、暗角和色调映射仍由相机配置控制。

源码版可用现有停播预览按时间取帧。以下示例依次记录白闪开始、峰值和消退后的画面。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 preview material flash=white capture seek=80 capture seek=600 capture
```

毛玻璃属于屏幕空间 UI。使用 `gui.frosted_glass()` 获得可复用组件，可设置模糊半径、染色、透明度与启用状态。先绘制背景，再在容器区域绘制毛玻璃，最后绘制该容器的文字和按钮。Metal 宿主每帧只在第一块毛玻璃需要时保存一份 GPU 背景；面板外保持清晰。当前公开引擎的 Editor GUI 锁升级后才会获得这组组件接口，其它原生后端需分别完成实现和验收。

正式工作流以可复用的配置、每相机效果层、显式权重和注入阶段为基础。现有 `be.post/1` 出包行为保持原有顺序。参见 [Unity 6 URP Volume Overrides](https://docs.unity.com/en-us/engine/6000.0/manual/post-processing-and-full-screen-effects/urp/add-post-processing)、[UE5 Post Process Materials](https://dev.epicgames.com/documentation/unreal-engine/post-process-materials-in-unreal-engine) 和 [UE5 Background Blur Widget](https://dev.epicgames.com/documentation/en-us/unreal-engine/using-the-background-blur-widget-in-unreal-engine)。

## 软件基线

实现：`src/render/Post.wang`（纯 Wang，CPU，确定性）。状态口径见 `docs/unity-parity.md`。

## 1. 链路

`post_apply(img, scratch, settings)` 顺序：bloom → tonemap → vignette → saturation → gamma。

| 效果 | 语义 |
|---|---|
| `tonemap` | Reinhard：`v' = v*255/(v+255)`（逐通道，8-bit 整数） |
| `brightness_contrast` | `v' = clamp((v-128)*k + 128 + b)` |
| `saturate` | 围绕 luma（54/183/19 权重）线性插值；0 = 灰度，1 = 恒等 |
| `vignette` | `factor = 1 - s * d²`，d 为到画面中心归一化距离 |
| `gamma` | `v' = 255*(v/255)^(1/g)`；g=1 恒等 |
| `bloom` | 亮度阈值提取到 scratch → 可分离 box blur → 按强度加回 |
| `box_blur` | 水平写临时图、垂直写回，边界按有效像素平均 |

`scratch` 由调用方复用（同尺寸），每帧不新建大对象。

## 2. 验收

| 项 | 状态 | 证据 |
|---|---|---|
| tonemap 整数映射 | done | `tests/Post.test.wang` 6/6 |
| 亮度/对比恒等与偏移 | done | 同上 |
| vignette 中心比角落亮 | done | 同上 |
| bloom 扩散且远处不受影响 | done | 同上 |
| saturation 0/1 语义 | done | 同上 |
| 全链路双跑 hash 一致 | done | 同上 |
| 解释器 + native AOT | done | 均通过 |
| 接入主渲染循环 / 编辑器视图 | done（默认关闭） | hub：`--post` 打开；编辑器：`p` 键切换。默认关闭保证既有 frame hash 不变 |
| FXAA / 色彩分级 LUT / 景深 | planned | — |

## 3. 边界

- 全 CPU 软件实现；GPU 后处理需要图形后端（深度/交换链仍 blocked）。
- 浮点路径固定输入顺序，双跑确定；不读墙钟、不读随机。
