# Particle system (CPU side)

纯 Wang，无宿主 FFI、无 GPU 调用。本轮只做 CPU 模拟 + 软件单批提交；GPU compute
与 GPU 实例化渲染为 `planned`（见末尾）。

## 模块布局

| 文件 | 职责 |
|---|---|
| `src/particles/pool.wang` | SoA 对象池：定长容量、复用槽位、每帧零分配 |
| `src/particles/sim.wang` | 重力 / 线性阻力 / 点吸引子 / 平面碰撞（反弹系数）/ 寿命与大小、颜色曲线 |
| `src/particles/emit.wang` | 发射器：速率、锥形/球形方向、burst；确定性种子 LCG |
| `src/particles/render.wang` | 存活粒子压成 billboard 四边形，走 `src/ui/batch.wang` 同一批次，一次提交 |
| `benchmarks/particles_bench.wang` | 10 万粒子 native AOT 基准（P50/P99、分配数、draw call、内存） |
| `tests/particles.test.wang` | 6 用例：确定性、零分配、池复用、碰撞、曲线回收、单批 |

## 数据布局（SoA）

每粒子一条属性一列 `List`，初始化时按容量预填，模拟/发射器/渲染循环只 `set`
已有槽位，不再 `push` 或新建对象。

| 属性 | 类型 | 列 |
|---|---|---|
| 位置 | float64 ×3 | `px, py, pz` |
| 速度 | float64 ×3 | `vx, vy, vz` |
| 寿命 | float64 ×2 | `life`（剩余）, `life_max`（初始） |
| 归一化年龄 | float64 ×1 | `tnorm`（0..1） |
| 大小曲线 | float64 ×2 | `size0, size1` |
| 颜色曲线 | float64 ×8 | `cr0,cg0,cb0,ca0` → `cr1,cg1,cb1,ca1` |
| 存活标记 | int64 ×1 | `state`（1 活 / 0 空槽） |

**每粒子 20 个 8 字节槽 = 160 B**（native AOT 打包口径，不含解释器装箱开销）。

## 内存计算（10 万粒子）

```
160 B/particle × 100000 / 1048576 = 15.26 MB
```

基准程序实测输出 `160 B/particle, 15.25 MB total`（截断口径）。

## 性能实测（native AOT，640×360，30 帧采样）

| 项 | 目标 | 实测 |
|---|---:|---:|
| 单帧 P50 | 给数 | **103.0 ms** |
| 单帧 P99 | 给数 | **115.0 ms** |
| 每帧池分配 | 0 | **0**（SoA 槽位长度全程不增长） |
| draw call | 1 | **1**（全部 billboard 共用默认图集，顶点色走曲线） |
| 内存 | 给数 | **15.26 MB**（160 B × 100k） |

复跑：

```powershell
wang build-bin benchmarks\particles_bench.wang --backend native --no-plugins -o build\part-bench
.\build\part-bench\blackengine.exe --frames 30
# RESULT: PASS  active=100000 draw_calls=1 pool_allocations=0
```

> 口径说明：10 万粒子仍走软件 billboard 路径，顶点/四边形经现有 UI 批次提交；
> 耗时主要在逐粒子 SoA 读写与批次顶点装填，未做 GPU 实例化。P50/P99 随机器
> 与 debug/release 工具链波动，以上为本机 release 工具链构建实测。

## 行为约定

- **确定性**：发射器用种子 LCG（`state = (state*1103515245 + 12345) mod 2^31`）；
  同种子 + 同更新序列，双跑位置逐位一致（测试 `same_seed_two_runs_are_bit_identical`）。
- **碰撞**：落到 `ground_y` 平面后钳制高度，法向速度按 `bounce` 反弹；切向速度保留。
- **曲线**：`tnorm = 1 - life/life_max`；大小与 RGBA 在起点/终点间线性插值；
  寿命到 0 立即回收槽位。
- **池复用**：容量满时新 spawn 返回 -1；回收槽位进空闲栈，后续 spawn 复用，不扩容。

## `planned`（本轮不做）

- **GPU compute 模拟**：位置/速度/寿命迁移到 Vulkan 计算管线并行推进；当前为
  纯 CPU 单线程。依赖真 GPU 管线车道，无 compute 管线前不落地。
- **GPU 实例化渲染**：billboard 用实例化绘制一次提交，替代软件逐四边形装填；
  当前批次产出已是 1 个 draw call，但顶点数据仍在 CPU 侧经软件路径落帧缓冲。
- **贴图粒子 / 图集 UV**：当前 billboard 为纯色顶点色，无纹理采样。
- **三角形/带拖尾粒子、力场体积、噪声扰动**：未实现。

## 边界

- 只改 `src/particles/`、`tests/particles.test.wang`、`benchmarks/particles_bench.wang`、
  本文档与 `docs/unity-parity.md` 粒子格；未碰 `src/graphics/`、`src/ui/`、`src/platform/`。
- 未 commit / push / tag。
