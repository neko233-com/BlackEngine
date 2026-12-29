# 性能档位、设备评分与可扩展覆盖

`src/render/PerformanceProfile.wang` 是纯 Wang、无 IO/时钟/随机/全局状态的性能配置核心。原生提供 **低 / 中 / 高 / 极致** 四个稳定档位（id 0..3），并根据设备输入给出 0..1000 分和推荐档位。项目或玩家可以通过有界覆盖项微调，不修改引擎默认预设。

## 四档默认值

| 字段 | 低 | 中 | 高 | 极致 |
| --- | ---: | ---: | ---: | ---: |
| `render_scale_percent` | 67 | 75 | 100 | 100 |
| `shadow_map_size` | 512 | 1024 | 2048 | 4096 |
| `shadow_cascades` | 1 | 2 | 3 | 4 |
| `virtual_shadow_map` | false | false | true | true |
| `vsm_virtual_pages` / `vsm_physical_pages` | 0 / 0 | 0 / 0 | 2048 / 512 | 8192 / 2048 |
| `gi_probes` / `gi_bounces` | 0 / 0 | 64 / 1 | 256 / 2 | 1024 / 3 |
| `lod_error_percent` | 200 | 150 | 100 | 75 |
| `visibility_percent` | 50 | 75 | 100 | 150 |
| `texture_mip_bias` | 2 | 1 | 0 | 0 |
| `particle_budget` | 4096 | 16384 | 65536 | 262144 |
| `post_quality` | 0 | 1 | 2 | 3 |
| `target_fps` | 30 | 60 | 60 | 120 |

`TierName` 返回 `low/medium/high/ultra`，`TierLabel` 返回 `低/中/高/极致`，`TierFromName` 同时接受两种写法。`Preset(tier)` 总是返回独立对象；`ValidSettings` 校验全部范围；`SettingsText` 输出一行可读摘要。

## 设备评分

`DeviceInfoNew(cpu_cores, memory_mb, gpu_score, vram_mb, storage_mbps, display_pixels, refresh_hz)` 接收调用方探测到的设备信息。`ScoreDevice` 对每项先截断再计分：

| 分量 | 满分 | 公式 |
| --- | ---: | --- |
| CPU | 200 | `clamp(cores,0,256) / 32 * 200`，上限 32 核 |
| 内存 | 150 | `clamp(MiB,0,1048576) / 32768 * 150` |
| GPU | 450 | `clamp(gpu_score,0,1000) / 1000 * 450`（`gpu_score` 由调用方基准或能力表给出） |
| 显存 | 150 | `clamp(MiB,0,262144) / 16384 * 150` |
| 存储 | 50 | `clamp(MB/s,0,20000) / 5000 * 50` |

分数总和仍截断到 0..1000。`Recommend`：`<200` 低，`<450` 中，`<700` 高，其余极致；当显示像素 `>= 3840*2160` 且分数 `<700` 时降一档，避免 4K 下默认帧目标过高。负输入按 0 处理，超大输入按满分截断。

## 用户和项目覆盖

```wang
const o = perf.NewOverrides();
Assert(o.Set("render_scale_percent", 80));
Assert(o.Set("virtual_shadow_map", 0));
Assert(o.Set("vsm_virtual_pages", 0));
const r = perf.Resolve(2, o);
Assert(r.ok);
```

允许覆盖的键及范围：`render_scale_percent` 50..200、`shadow_map_size` 256..16384、`shadow_cascades` 1..4、`virtual_shadow_map` 0/1、`vsm_virtual_pages` 0..65536、`vsm_physical_pages` 0..16384、`gi_probes` 0..16384、`gi_bounces` 0..4、`lod_error_percent` 25..400、`visibility_percent` 25..400、`texture_mip_bias` 0..4、`particle_budget` 0..1048576、`post_quality` 0..3、`target_fps` 30/60/120。未知键和越界值在 `Set` 时拒绝并写入 `error`，不修改已有覆盖；`ApplyOverrides` 对组合结果再次校验，失败时返回原预设，不发布半套设置。

## VSM 接入

档位字段 `virtual_shadow_map`、`vsm_virtual_pages`、`vsm_physical_pages` 直接对应 [VirtualShadowMap](virtual-shadow-map.md) 的配置；高/极致默认启用，低/中默认关闭。该字段目前是质量配置，尚未自动创建 GPU 阴影页。

## Player 与渲染接线

- 原生 `src/Player.wang`：`PlayerSetQuality(surface, tier)` / `PlayerSetQualityOverrides(surface, tier, overrides)` 解析并事务式应用设置；`PlayerQualityTier/Applied/Text/Json/Shadows` 读取状态。显式应用后：
  - `render_scale_percent != 100` 时场景先渲染到缩放内部目标，再最近邻放大到 `Surface.frame`，输出尺寸保持不变；内部目标随档位复用，不跨帧新建。
  - `virtual_shadow_map` 同步到 `world.light.casts_shadow`，软件 Player 高/极致走阴影 pass，低/中关闭；GI 仍由既有 `PlayerEnableGi` 单独控制。
  - 未调用 `PlayerSetQuality*` 时 `quality_applied=false`，默认帧哈希不变；非法档位或非法覆盖组合不改变现有状态。
- Web Player：`tools/pack-web.ps1 -Quality low|medium|high|ultra` 注入 `data-quality`；`web/player.mjs` 校验取值并缩放 canvas 物理渲染宽度（低 67%、中 75%、高/极致 100%）。该路径只实现渲染缩放，WebGPU 玩家当前没有 VSM/动态阴影页。
- 测试：`tests/PlayerQuality.test.wang` VM/native 各 1/1，覆盖默认不应用、低档缩放改变帧、高档阴影开关、非法档位拒绝、覆盖 VSM 关闭、80% 缩放的 JSON/文本输出与非法组合回滚。

## 子系统桥接与 Editor 接入

`src/render/QualityBridge.wang` 把四档设置映射为实际子系统配置，保持固定 tick 模拟确定性：

| 子系统 | 映射 |
| --- | --- |
| GI（`AutoGiFromQuality`） | 低关闭；中 64 探针/1024 三角形/1 反弹；高 256/2048/2；极致 1024/4096/3 |
| VSM（`VsmConfigFromQuality` / `VsmCacheFromQuality`） | `page_size=1024`，物理页/虚拟页/clipmap 由档位给出；低/中关闭 |
| 粒子（`ParticlePoolCapacity` / `VfxCapacity`） | 池预算 4096/16384/65536/262144；VFX 实例容量上限 4096 |
| 显示（`DisplayFromQuality`） | `DisplayProfile.Resolve("fhd", ..., render_scale_percent, ...)` |
| LOD（`LodErrorLimit`） | 基准误差 Q16 × `lod_error_percent / 100` |
| 物理（`PhysicsFromQuality`） | sweep-prune broadphase；高/极致 GJK-EPA，极致 TGS-Soft；固定 tick 与 `MaxContactPoints` 不变 |

`src/editor/Editor.wang` 新增 `EditorSetQuality` / `EditorSetQualityOverrides` / `EditorQualityTier` / `EditorQualityApplied` / `EditorQualityText` / `EditorQualityJson`；显式应用后同步阴影与后处理开关，非法档位或非法覆盖组合拒绝并保持上一状态；未应用时编辑器默认帧哈希不变。

验证：`tests/QualityBridge.test.wang` VM/native 各 1/1；`tests/EditorQuality.test.wang` VM/native 各 1/1；`src/render/QualityBridge.wang`、`src/editor/Editor.wang` 严格所有权均通过。

## 自定义档位、基准输入与能力探测

`src/render/QualityRegistry.wang` 提供三项纯 Wang 确定性能力：

- `BenchmarkGpuScore(frame_us, budget_us)`：对帧耗时样本取中位数并映射到 0..1000 `DeviceInfo.gpu_score`，无墙钟、无随机源。
- `DeviceCaps` + `CapabilityTier(caps, device)`：按后端（WebGPU/Metal/Vulkan/D3D12）、最大纹理、MRT 附件数、计算 workgroup 与存储预算限制推荐档位。
- `QualityRegistry.Register/Resolve/Has/Count/NamesText`：最多 8 个命名自定义档位，基于 0..3 预设 + `perf.Overrides` 事务校验；`PlayerSetQualityNamed` / `EditorSetQualityNamed` 接入运行时与编辑器。

验证：`tests/QualityRegistry.test.wang` 2/2 VM+native，`tests/PlayerQuality.test.wang` / `tests/EditorQuality.test.wang` 3/3 VM+native，Kiri Windows PE32+ Wine `kiri-quality-registry-ok`。

## 已验证

- `tests/PerformanceProfile.test.wang`：VM 4/4，native 4/4；覆盖四档名称/标签、单调预设、设备评分边界与 4K 降档、覆盖项拒绝与事务回滚、非法设置校验。
- `src/render/PerformanceProfile.wang --ownership` 通过。

## 边界

- 没有自动运行设备基准；`gpu_score` 由宿主探测/基准或能力表提供，结果只与输入有关。
- 尚未把档位接入渲染器、物理、粒子和 Player 设置热更；当前是配置/评分/覆盖核心。
- 自定义档位可通过 `Preset(base)` + `ApplyOverrides` 组合，或在业务层保存自己的 `QualitySettings`；还没有独立的命名档位注册表或 UI。

### 原生 BE4 质量覆盖下发（BEP5）

`tools/publish-bundle.ps1` 签发的 `BPQ1` 目录现在可由 `tools/update-bundle.ps1` 解析并派生 `BEP5` 原生包：`tools/test-live-quality-channel.ps1` 验证 `BPQ1` → `BEP5`（`tier=2, mask=65, render_scale_percent=80, gi_probes=128`）离线复现与 5 例非法签名目录拒绝；`tools/test-bep5-native.ps1` 编译 `tools/windows/emit-host.ps1` 的真实 `BundleData::load` 读回同一包并拒绝越界值。覆盖键范围与 `PerformanceProfile.OverrideIssue` 已统一。Android `BundleStore.Catalog`/`PlayerActivity` 与 iOS `BundleFeed.Catalog`/`Player.installSettings` 已接入同一 BPQ1 目录解析与质量回执：`GraphTest` 216 例负向 + BPQ1 正反例、Android 全量 Java 编译、iOS iOS18-simulator Swift 类型检查通过；原生渲染管线的四档质量缩放、模拟器/真机逐帧读回仍未验证。
