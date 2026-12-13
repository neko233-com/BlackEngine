# URP 风格管线资产 + 单帧入口（`src/render/urp_pipeline.wang`）

纯 Wang、确定性、零全局可变状态。把已验证的切片（engine_frame / camera_stack / post_volume /
pipeline.render_scene / GPU probes）编排成一条可配置管线。模块内没有顶层 `var`，没有墙钟、随机源。
状态只通过 `UrpAsset`（配置）、`UrpScratch`（跨帧复用缓冲）和 `UrpFrame`（逐 pass 统计 + 结果）传递。

## 公开 API

| 符号 | 说明 |
|---|---|
| `UrpAsset` | 7 个 feature 开关 + `width/height` 渲染尺度 + `stack: CameraStack` 相机栈入口 + `volume: VolumeParams` 后处理参数 |
| `UrpScratch` | `scene_img / composed_img / post_img / final_img` 四张预分配图 + `volume_scratch` + `stack_scratch` + `render_stats`。用 `urp_scratch_new(asset)` 建一次，跨帧复用 |
| `UrpFrame` | `ok/error`、`path`（`full`/`software`）、`passes`、各 pass 统计、`final_img`、`final_nonblack`、`final_hash` |
| `minimum_asset()` | 最小预设：**只 scene + tonemap**，64×48，全部 GPU probe 关闭；无需 Vulkan |
| `default_asset()` | 全 feature 预设：depth + shadow + tonemap + bloom + vignette + ui + post_volume，64×48 |
| `urp_validate(asset) -> string` | 显式校验；`""` 表示合法，否则返回精确错误串 |
| `urp_full_path(asset) -> bool` | 是否走 `engine_frame` 快捷键 |
| `urp_scratch_new(asset)` / `urp_scratch_ready(scratch, asset)` | 缓冲构造 / 尺寸一致性校验 |
| `render_urp(asset, scene, camera, scratch, out_path) -> UrpFrame` | 单帧渲染入口。`out_path == ""` 不落盘，否则保存最终图 PNG |
| `urp_describe(f)` | 单行日志/测试摘要 |

## 显式规则（不支持组合直接报错，不静默降级）

1. **depth 与 shadow 相互独立，均合法**。`depth` 只加一层来自 D32 附件的 16% 弱颜色叠加；
   `shadow` 只记录 PCF 统计，**没有颜色遮罩**。`depth=true/shadow=false`、
   `depth=false/shadow=true`、两者都关都合法。
2. **post_volume 独占 tonemap/bloom/vignette**。`post_volume=true` 时独立的
   `tonemap/bloom/vignette` 开关必须为 `false`，否则报
   `urp_pipeline: post_volume owns tonemap/bloom/vignette; standalone flags must be false`。
   效果由 `asset.volume`（`VolumeParams`）配置。
3. **bloom/vignette 只经定点 post_volume 通道暴露**；独立 post 路径只支持 tonemap。
   `!post_volume && (bloom || vignette)` 报
   `urp_pipeline: bloom/vignette require post_volume=true`。
4. **engine_frame 快捷键要求 `volume.tonemap=true`**：其 GPU scene pass 恒定做 Reinhard tonemap。
   想关 tonemap 就走 software 路径（`post_volume=false, tonemap=false`）。
5. **depth/shadow/ui 读回需要 Vulkan**。loader 缺失时 `ok=false` + 精确错误
   （`urp_pipeline: Vulkan loader not available for ...`），绝不静默返回空 pass。
   `minimum_asset()` 不触发任何 GPU probe，所以无 Vulkan 也能跑。
6. 渲染尺度必须 `> 0`；相机栈必须 1..4 entry（沿用 `camera_stack.stack_validate`）；
   scratch 尺寸必须与 asset 尺度一致；`volume` 参数越界沿用 `post_volume.volume_validate`。

## 两条路径

- **full**：`urp_full_path(asset)` 为真（depth+shadow+ui+post_volume+volume.tonemap）。
  调 `engine_frame.engine_frame()` 串起 GPU scene/post、depth、shadow、ui，再把
  `engine_frame.final_img` 拷到 `composed_img`，用 `volume`（显式复制一份并把 `tonemap` 置
  `false`，避免二次 tonemap）做 bloom/vignette/brightness/contrast/saturation → `post_img`。
- **software**：其余配置。模块内轻量确定性平面着色软件光栅 `soft_scene()` → `composed_img`；按开关叠加
  depth probe（`alpha=41`）与 ui probe（`alpha=192`，仅非黑源像素）；shadow 只取统计；
  后处理走 `post_volume.volume_render()` 或 `post.tonemap()`。
- 两条路径都以 `camera_stack.stack_resolve()` 收尾：每帧把 `post_img` 绑为所有 entry 的
  `source`，结果写入 `scratch.final_img`。默认 entry 为全屏 `none` clear，是逐位恒等 blit。

## 逐 pass 统计映射（UrpFrame 字段）

| pass | 字段 |
|---|---|
| scene | `scene_pixels`（full: GPU 覆盖像素；software: `RenderStats.pixels`） |
| depth | `depth_diff_pixels` |
| shadow | `shadow_lit / shadow_occluded / shadow_max_diff` |
| post | `post_nonblack / bloom_bright_px / tonemap` |
| ui | `ui_quads / ui_mismatch` |
| camera stack | `stack_drawn / stack_blit_pixels` |
| 最终 | `final_nonblack / final_hash / final_img` |

`passes` 字符串列出实际启用的 pass（如 `scene+depth+shadow+volume(tonemap)(bloom)(vignette)+ui+stack`）。
`passes`、`error`、统计与 `final_hash` 都是纯函数结果，双跑逐位一致；`pipeline.RenderStats` 的
`ms_setup/ms_raster` 是 stopwatch 信息量，不进入 `UrpFrame`，不参与确定性判定。

## 已知限制（明示，不藏）

- **shadow 只有统计，无颜色遮罩**：GPU shadow 模块不暴露颜色图；本模块只记录 lit/occluded/max_diff，
  不伪造阴影遮罩。
- **skybox `[blocked]`**：`camera_stack.stack_validate` 明确拒绝 `clear="skybox"`，
  只支持 `solid|none`（见 `tests/camera_stack.test.wang`）。
- **GPU volume 通道未接 `[blocked]`**：后处理是 CPU 定点（`post_volume.wang` / `post.wang`），
  没有 GPU volume UBO / texture 通道；pipeline 不假设存在该能力。
- **真 SRP 资产序列化未做 `[blocked]`**：`UrpAsset` 是代码内构造的 Wang class，
  没有 YAML/JSON 资产文件、GUID 引用或编辑器序列化。
- **每帧大对象分配**：本模块的四张图 + volume/stack/render scratch 全部预分配复用；
  但下游 `pipeline.render_scene()` 内部自建 z-buffer List，`gpu_*` probe / `engine_frame`
  内部每次调用都创建并销毁 Vulkan 资源——这些是已验证切片的既有行为，本模块未改动。
- full 路径的 scene 是 GPU 相机透视投影 + 调色板（engine_frame），software 路径是模块内轻量透视
  平面光栅；两条路径的像素不同是预期，测试只断言各自路径内的性质与双跑一致性。
- software 路径的 `soft_scene()` 是**平面着色、flat 平均法线光照、不采样纹理**的简化光栅；
  没有 z-buffer 遮挡精度、没有 backface cull 的阴影 pass。最小路径无需 Vulkan、无需 stopwatch。
  Wang 自链接器已将 `.reloc` 放在末尾按实际大小布局，避免原先与 `.idata` 重叠。需要完整软件渲染 baseline 请直接用
  `pipeline.render_scene()`，本管线不重复那条已验证路径。

## 透视路径验证（2026-12-12）

两端各 12 项通过。64×48 full 双跑 hash 均为 `-4619564467206959`，亮像素 376；关闭可选效果时与 engine_frame 同为 `-612296470631220`。minimum 未变。另有不跳过设备检查的 [160×96 验证](visual-verification.md)。

## 旧正交路径历史证据

见 `tests/urp_pipeline.test.wang`（自带 `Io.Println` 数字证据）。命令：

```powershell
$w = (Resolve-Path ../wang/target/release/wang.exe).Path
& $w check src\render\urp_pipeline.wang
& $w test tests\urp_pipeline.test.wang -j 1
& $w test tests\urp_pipeline.test.wang --native
```

结果（本车道仅新模块/新测试；全量由整合者负责）：

| 命令 | 结果 |
|---|---|
| `& $w check src\render\urp_pipeline.wang` | exit 0 — `ok: 29 module(s), 616 function(s), 73 struct(s)` |
| `& $w check tests\urp_pipeline.test.wang` | exit 0 — `ok: 30 module(s), 630 function(s), 73 struct(s)` |
| `& $w test tests\urp_pipeline.test.wang --native` | exit 0 — `native: 12 passed, 0 failed, 0 unsupported, 1 file(s)` |
| `& $w test tests\urp_pipeline.test.wang -j 1` | exit 0 — `result: 12 passed, 0 skipped, 0 failed, 12 total`（修改后复跑） |

Vulkan 相关测试全部以 `if !vk.linked() { return; }` 保护；本机 loader 可用时 full 路径实测通过。
关键数字（解释器 `-j 1 -v` 实跑）：`full determinism hash1=hash2=6707070438384402, nonblack=3072, bright_px=501`；
`full baseline urp_hash=ef_hash=-1494796450691965`；`minimum raw_hash=-3571775726707092, tonemap_hash=3721466005051650, scene=144, nonblack=72`；
`depth/shadow independence depth_diff=0, shadow_lit=1169, shadow_dark=528`；
`camera stack blit_px=768, nonblack=18, outside=0`。
PNG 落盘：`build/shots/urp-minimum.png`、`build/shots/urp-full.png`，断言签名 `89504e47`
且 `final_nonblack > 0`。
