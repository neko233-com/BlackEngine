---
name: blackengine-optimization
description: BlackEngine 性能优化：性能档位与 DeviceCaps（低/中/高/极致）、帧预算测量、内容寻址增量构建缓存、并行构建、模块裁切（modules plan/verify）、热路径零分配、合批与 SoA 池、Profiler/调试器入口与前后对比证据。用于性能问题定位、预算超限、构建变慢或产物体积裁剪。
license: MIT
metadata:
  author: neko233-com
  version: "0.1.0"
---

# BlackEngine 性能与预算

**Related skills:** `blackengine-rendering`、`blackengine-ui`、`blackengine-testing`、`blackengine-wang-patterns`。

先测量再改。性能改动必须给出**同环境前后对比**（命令、输入、硬件/后端、数字），不能凭感觉。

## 1. 先选对工具

| 问题 | 入口 | 文档 |
| --- | --- | --- |
| 设备档位与降级 | `src/render/PerformanceProfile.wang`、`DeviceCaps` + `CapabilityTier` | `docs/performance-tiers.md` |
| 帧时间/分配预算 | `tools/frame-budget.mjs`、`tools/measure-players.ps1`、`beci plan` | `docs/frame-budget.md` |
| 帧级调试 | `src/render/FrameDebugger.wang`、`tools/frame-debugger` 相关脚本 | `docs/performance-debugger.md`、`docs/frame-debugger.md` |
| 引擎基准 | `build/be/blackengine bench`、`scripts/bench.ps1`、`benchmarks/` | `docs/bench.md` |
| 构建/测试慢 | `Invoke-BeBuildBin` 内容寻址缓存、`WANG_BUILD_JOBS`、`be dev`、`-Force` / `-NoCache` | `docs/fast-dev.md`、`docs/build-cache` 测试 |
| 产物裁剪 | `be modules plan|build|verify`、`be modules init` | `docs/player-modules.md` |
| 模块剥离 | `prune_modules`（可达性 BFS + 符号证据） | `docs/unity-parity.md` |
| 纹理/字体/资产管线 | `TexturePack`、`cook-texture`、`cook-font`、`atlas-stack` | `docs/texture-*.md`、`docs/font-*.md` |

## 2. 热路径规则

- 每帧不新建大对象：缓冲/数组/池在初始化时分配，在实例内复用；`Step`/`Render` 中不 `List.New()`、不整表复制。
- 引擎不使用 `gc.collect` 掩盖分配。
- 批量优先：UI 相邻兼容几何与字形合并批次；2D 图集与精灵批处理；3D 静态网格烘焙；同屏粒子用池。
- 数据布局优先 SoA 与定长数组；碰撞候选/事件按确定性顺序插入排序，避免每步重排大树。
- 定点/整数运算优于浮点热路径；但不要为了微优化牺牲确定性。
- 资源加载按需 + 引用计数 + 句柄；不要每帧读盘或重复解析。

## 3. 优化流程

1. **复现与量化**：记录场景、输入、设备、后端、分辨率、帧预算指标（P50/P99、尾延迟、分配、批次）。能用脚本复现就不要靠肉眼。
2. **定位**：先看批次数、绘制调用、分配峰值、物理/模拟耗时、GC/所有权检查；查 `be bench` 基线。
3. **最小改动**：一次只改一个变量；保留行为与确定性测试通过。
4. **回归**：重跑同条件测量；跑相关 VM + native 测试；记录数字与哈希。
5. **限制**：写明是否为 debug 构建、是否同一进程热身后、是否含启动时间。

## 4. 常用命令

```powershell
pwsh -NoProfile -File ./scripts/build.ps1                 # 走增量缓存
pwsh -NoProfile -File ./tools/be.ps1 build -Force        # 强制重编
pwsh -NoProfile -File ./tools/be.ps1 build -NoCache
pwsh -NoProfile -File ./scripts/test-build-cache.ps1
pwsh -NoProfile -File ./tools/be.ps1 modules plan <project> high web
pwsh -NoProfile -File ./tools/be.ps1 modules verify <out>
```

- 并行构建：设置 `WANG_BUILD_JOBS`（按机器核数）；缓存键覆盖编译器哈希、宿主/目标、参数、`wang.toml`/`wang.lock` 与 `wang package-graph` 的本地模块（命中前重算产物 SHA-256，损坏自动重编）。
- 发布体积：按实际 import 裁模块；`be package-graph <dir> --json` / `tools/package-graph.ps1` 核对诊断。
- 性能档位：项目用有界覆盖微调，不改引擎默认预设。

## 5. 反模式

- 用 `sleep`/空循环对比说“优化了”。
- 在不同机器/后端/分辨率下对比前后数字。
- 为性能取消校验、关闭确定性或跳过测试。
- 在 debug 构建上测完就宣布发行性能达标。
