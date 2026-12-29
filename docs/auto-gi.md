# 自动全局光照（AutoGi，内置可选模块）

参考腾讯 MagicDawn（`DawnUnity_Plugins`）的静态烘焙管线思路：自动读取场景包围盒与几何、自动布置探针、太阳/天空直接光、多次漫反射反弹、阴影遮罩、昼夜混合、可选方向反射/六向 cubemap 与自动 lightmap 图集。实现为 BlackEngine 内置的纯 Wang CPU 模块 `src/render/AutoGi.wang`，不依赖外部插件、宿主 DLL、C/C++ 或 GPU compute。

**默认关闭。** `AutoGiConfigDefault()` 返回 `enabled = false`，未显式开启时 `AutoGiBake` 直接拒绝；默认渲染路径和帧哈希不变。启用方式：调用方设置 `enabled = true`；Player 使用 `PlayerEnableGi`，编辑器使用 `EditorEnableGi`，渲染器使用 `pipeline.RenderSceneGi` / `RenderBandGi`。

## 快速接入

```wang
import "src/render/AutoGi.wang" as gi;

fn BakeRoom(sc: scene.Scene) -> gi.AutoGiVolume {
    const cfg = gi.AutoGiConfigDefault();
    cfg.enabled = true;          // 显式开启
    cfg.spacing = 1.0;           // 探针间距，按 max_probes 自动退化
    cfg.max_probes = 128;
    cfg.bounces = 2;             // 0..8 次漫反射反弹
    cfg.shadow_mask = true;      // 太阳直射遮挡
    cfg.reflections = false;     // 可选方向反射查询
    cfg.lightmap = true;         // 可选自动 lightmap 图集
    cfg.lightmap_size = 128;
    cfg.lightmap_texel = 1.0;
    cfg.lightmap_dilate = 1;
    cfg.sky_color = image.PackRgb(96, 112, 140);
    cfg.night_sky_color = image.PackRgb(10, 14, 32);
    const v = gi.AutoGiBake(sc, cfg);
    Assert(v.ok);
    return v;
}
```

场景来自现有 `scene.Scene`：只读取可见实体的网格、变换、材质反照率和方向光。无需手写探针盒或 UV2。

## 查询

```wang
const day = gi.AutoGiSample(v, x, y, z, nx, ny, nz, 0.0);   // t=0 白天
const night = gi.AutoGiSample(v, x, y, z, nx, ny, nz, 1.0); // t=1 夜晚
const shaded = gi.AutoGiShade(v, x, y, z, nx, ny, nz, albedo, 0.5);
const refl = gi.AutoGiReflection(v, x, y, z, dx, dy, dz, 0.5); // 需要 cfg.reflections = true
const cube = gi.AutoGiReflectionCubemap(v, x, y, z, 0.5);      // 六向，未开启返回空表
const shadow = gi.AutoGiShadowFactor(v, x, y, z, nx, ny, nz);   // 0 阴影 / 255 直射 / -1 拒绝
const lm = gi.AutoGiLightmapSample(v, chart, x, y, z, 0.5);    // 自动 lightmap 图集采样
```

- `AutoGiSample` 返回线性 RGB24；越界、零法线、时间参数越界、无可见角点返回 `-1`。
- `AutoGiReflection` 在 `reflections = false` 或参数非法时返回 `-1`；`AutoGiReflectionCubemap` 返回 6 项（+X,-X,+Y,-Y,+Z,-Z）或空表。
- `AutoGiShadowFactor` 在 `shadow_mask = false` 时返回 255；越界/非法返回 `-1`。
- `AutoGiLightmapSample` 使用自动逐三角形展开、shelf 打包、边界膨胀后的昼夜图集；非法 chart/参数返回 `-1`。
- `AutoGiDescribe(v)` / `AutoGiLightmapDescribe(v.lightmap)` 输出探针、图集、反弹、三角形、间距、退化、膨胀与稳定哈希。

## 选项与预算

| 字段 | 默认 | 说明 |
|---|---|---|
| `enabled` | `false` | 可选开启；关闭时拒绝烘焙 |
| `spacing` | `1.0` | 初始探针间距（世界单位） |
| `max_probes` | `128` | 探针硬上限；超限时自动放大间距并置 `degraded = true` |
| `max_triangles` | `4096` | 场景可见三角形上限；超限明确拒绝 |
| `bounces` | `2` | 漫反射反弹次数，0..8 |
| `sky_color` / `night_sky_color` | 蓝灰 / 深蓝 | 白天与夜晚天空辐照度 |
| `shadow_mask` | `true` | 太阳直射遮挡（关闭后忽略遮挡） |
| `reflections` | `false` | 是否允许方向反射 / cubemap 查询 |
| `lightmap` | `false` | 是否随 bake 自动生成 lightmap 图集 |
| `lightmap_size` | `128` | 图集边长 8..512；放不下明确拒绝 |
| `lightmap_texel` | `2.0` | 每 texel 世界单位，>0 且 ≤100 |
| `lightmap_dilate` | `1` | 图集边界膨胀轮数 0..8 |

## 渲染器 / Player / 编辑器接入（可选）

```wang
// 渲染管线：默认 RenderScene 不变；显式使用 GI 时调用 RenderSceneGi
const ok = pipeline.RenderSceneGi(sc, cam, img, pipeline.RenderStatsNew(), volume, 0.0);
// 分带截图：pipeline.RenderBandGi(sc, cam, band, stats, fullHeight, offsetY, volume, t)

// Player：默认关闭；开启后帧内容变化，关闭后恢复默认帧哈希
Assert(player.PlayerEnableGi(surface, cfg));
player.PlayerSetGiTime(surface, 0.5);
player.PlayerDraw(surface, tick, color);
player.PlayerDisableGi(surface);

// 编辑器：默认关闭；开启后 Scene 视口消费 GI/lightmap，关闭恢复默认
Assert(editor.EditorEnableGi(st, cfg));
editor.EditorSetGiTime(st, 0.5);
editor.EditorRender(st, frame);
editor.EditorDisableGi(st);
```

`RenderSceneGi` 按顶点消费 `AutoGiVertexShade`：优先采样自动 lightmap 图集（`AutoGiLightmapSample`），无图集时回退探针采样；阴影遮罩已烘入 GI；`reflections=true` 时加入方向反射亮度项；昼夜 `t` 直接改变画面。关闭/非法 volume 时 `RenderSceneGi` / `RenderBandGi` 在写入前返回 `false`，`PlayerEnableGi` / `EditorEnableGi` 返回 `false` 并保留原状态。默认 `RenderScene`、Player/Editor 默认路径不分配 GI，帧哈希保持不变。

## 调试

```powershell
pwsh -NoProfile -File ./tools/auto-gi-debug.ps1
```

输出 VM/native 一致的文本 dump（包围盒、探针网格、太阳/阴影、lightmap 图集与 chart 矩形、前 N 个探针逐轴昼夜能量、样本/阴影/图集哈希），并在 `build/auto-gi-debug/day.png`、`night.png` 落盘昼夜图集。代码中可直接调用：

- `AutoGiDescribe(v)` / `AutoGiLightmapDescribe(v.lightmap)`：一行摘要
- `AutoGiDebugDump(v, max_probes)`：多行诊断（探针最多显示 64 个）
- `AutoGiDebugProbe(v, ix, iy, iz)`：指定探针位置、有效性与六轴昼夜 RGB
- `AutoGiSample` / `AutoGiShadowFactor` / `AutoGiReflection` / `AutoGiLightmapSample`：按坐标逐项对照
- `AutoGiNone()`：验证禁用/非法 volume 的拒绝路径

## 已验证

2026-12-23，macOS arm64，解释器与 native 均通过：

```powershell
pwsh -NoProfile -File ./tools/test-auto-gi.ps1
```

覆盖：
- `tests/AutoGi.test.wang` 8 项：默认关闭与非法配置拒绝、自动包围盒/探针与确定性哈希、阴影遮罩与绿色地面反弹、昼夜混合与可选反射、探针预算退化、阴影因子与六向 cubemap、lightmap 图集打包/膨胀/采样与小图集拒绝、顶点着色消费 lightmap/反射
- `tests/AutoGiRender.test.wang` 3 项：`RenderSceneGi` 画面差异/拒绝写入/夜晚差异、Player 可选开启/关闭恢复/夜晚差异、Editor 可选开启/关闭/夜晚差异
- 严格所有权检查 `src/render/AutoGi.wang` 通过；VM/native 输出逐行一致

## 边界（相对 MagicDawn）

已实现的是有界、确定性的 CPU 探针体积、自动 lightmap 图集与可选渲染/Player/编辑器接入：自动场景几何输入、探针布置、太阳/天空/反弹、阴影遮罩、昼夜、可选方向反射/cubemap、自动逐三角形展开/shelf 打包/膨胀/昼夜图集、`RenderSceneGi`/`RenderBandGi` 顶点消费、Player/Editor 开关与时间控制。

尚未实现（明确不冒充已完成）：GPU compute 烘焙、UV2/LUV 编辑器展平工具、接缝修复、纹理压缩编码（BC7/ASTC/ETC2 打包）、shadow mask 纹理导出、反射 cubemap 纹理、PRT/高阶球谐、云烘焙服务与编辑器实时烘焙预览 UI。当前软件渲染为顶点级 GI/lightmap 消费（与既有逐顶点光照模型一致），不是逐像素延迟着色；默认路径不受影响。

### 更高性价比替代方案（相对 MagicDawn 重型链路）

| MagicDawn 能力 | 本实现采用的更高性价比方案 |
|---|---|
| GPU compute / 云烘焙服务 | 纯 Wang 确定性 CPU 烘焙，受 `max_probes`/`max_triangles`/`lightmap_size` 硬上限约束；本机或 CI 直接执行，无外部服务/GPU 依赖 |
| L2/UV2 编辑器自动展平与 LUV 工具 | 自动逐三角形平面投影 + shelf 图集打包，无需手动 UV2 或编辑器工具；覆盖点由图集 chart 决定 |
| 接缝修复 | 每个 chart 预留 1 texel 间距 + 可配置膨胀轮数；不跨 chart 合并接缝 |
| 纹理压缩编码 | 复用现有 `src/assets/TexturePack.wang`（BC7/ASTC/ETC2）对生成的昼夜图集编码；AutoGi 本身保持未压缩 RGB24 便于检查 |
| Shadow mask 纹理导出 | 直射遮挡烘入探针与 lightmap，并提供 `AutoGiShadowFactor` 查询；软件渲染路径无需独立 shadow mask 贴图 |
| Reflection probe cubemap 纹理 | 六向探针能量查询 `AutoGiReflectionCubemap`，并在 `AutoGiVertexShade` 中以可选反射亮度项消费；不引入 cubemap 资源格式 |
| PRT / 高阶球谐 | 六轴有向辐照度 + 多次漫反射反弹；存储/采样更小，适合当前 CPU 软件管线 |
| 编辑器实时预览窗口 | 复用现有 `EditorRender` 视口：`EditorEnableGi`/`EditorDisableGi`/`EditorSetGiTime` 显式开启并直接消费 GI/lightmap，不新增独立烘焙窗口；默认关闭保持原帧 |
