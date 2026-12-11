# 后处理

实现：`src/render/post.wang`（纯 Wang，CPU，确定性）。状态口径见 `docs/unity-parity.md`。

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
| tonemap 整数映射 | done | `tests/post.test.wang` 6/6 |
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