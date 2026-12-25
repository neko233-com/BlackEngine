# Atlas Studio：内置 2D 精灵图集 / 瓦片集创作工具（AI 分组）

实现：`src/editor/AtlasStudio.wang`（纯 Wang）、`src/tools/AtlasStudioTool.wang`、
`tools/atlas-studio.ps1`、`tools/test-atlas-studio.ps1`、`tests/AtlasStudio.test.wang`。
内置示例资源位于 `editor/atlas-assets/`，仅用于 Editor 创作，分组为 `AI`。

## 编辑器专用资源边界

- `editor/atlas-assets/` 保存内置示例精灵、调色板、分类图集与 `catalog.json`。
- 34 个确定性程序化示例（71 个动画帧），尺寸 32×32 / 64×32，覆盖
  `terrain`（8）、`prop`（8）、`fx`（6）、`ui`（8）、`character`（4）；
  5 组调色板：`meadow`、`cavern`、`sunset`、`frost`、`neon`。
- 这些资源 **绝不** 打包进运行时 Player。`tools/atlas-studio.ps1` 与 CLI 均拒绝把
  内置资源写入任何含 `assets` 目录段的项目路径；`bake` 只允许写入 `editor/` 下。
- 若游戏需要这些图案，应通过工程自己的资源导入/烘焙流程生成工程本地资源，
  不直接引用 `editor/atlas-assets/`。

## `blackengine.atlas/1` 元数据

顶层字段：`format`、`image`、`w`、`h`、`padding`、`extrude`、`count`、`hash`、
`algorithm`（`shelf` | `maxrects-bssf`）、`sort`、`page`、`pages`、`fillRatio`
（面积占比 ×10000）、`wastedPixels`、`dedupSaved`、`dedupBytes`、`allowRotate`、
`pot`、`square`、`frames`；动画额外含 `animation`、`fps`、`durationTicks`、
`loop`、`columns`。

每个 frame 含：

- `name`、`x`、`y`、`w`、`h`：图集内矩形（旋转后为放置尺寸）；`frame` 同形对象。
- `src_x`、`src_y`、`src_w`、`src_h`、`sourceSize`、`spriteSourceSize`：
  原始尺寸与 trim 偏移，供拆解还原。
- `pivot_x`、`pivot_y`、`pivot`：锚点（像素）。
- `rotated`、`trimmed`、`alias`、`page`、`order`、`extrude`、`tags`。

`alias` 非空表示与同名目标共享同一矩形，不重复存储像素；`Validate` 校验目标存在、
矩形一致且无别名链。校验同时覆盖 schema、矩形重叠、sheet 边界、padding/extrude
间距、动画 `order` 连续性与 `animation.order` 名称序列。

### TexturePacker JSON 兼容导出

`export-meta <atlas.json> <out.json> [hash|array]` 输出 `frames` 与
`meta:{app,version,image,size,scale}`：

- `hash`：`frames` 为以精灵名为键的对象；`array`：`frames` 为数组，含 `filename`。
- 每项含 `frame`、`rotated`、`trimmed`、`spriteSourceSize`、`sourceSize`、
  `pivot`（归一化 0..1）、`alias`、`page`、`order`、`extrude`、`tags`。
- 不依赖外部 TexturePacker。

## 静态图集 DC 优化

静态 2D 场景按相同材质/混合/渲染层合并到同一张图集可显著降低 draw call
（DC）。本工具提供 TexturePacker 级确定性打包：

| 能力 | API / 参数 | 用途 |
|---|---|---|
| 算法 | `Pack` / `PackWith(..., algorithm)`：`shelf`、`maxrects-bssf` | BSSF 以 free-rect 分割与短边最佳适配提高填充率 |
| 排序 | `SortSprites(entries, mode)`：`height`、`area`、`width`、`name`、`none` | 默认按高度/面积降序，稳定按名称打破平局 |
| 去重 | `Dedup` / `FindDuplicates` + `alias` | 相同 RGBA 帧共享矩形，报告 `dedupSaved` / `dedupBytes` |
| 多页 | `PackMultiPage` / `PackMultiPageEx` + `MultiPageStats` | 在 `maxWidth × maxHeight` 内最小化页数与浪费像素，输出 `fillRatio` / `wastedPixels` |
| 旋转 | `allowRotate=1` | 90° CW 旋转放置，元数据 `rotated:true`，拆解自动逆转 |
| 裁剪 | `trim=1`（`Trim`） | 裁掉透明边，`spriteSourceSize` 保留偏移 |
| 扩边 | `extrude=N`（0..16） | 边缘像素外扩，避免线性采样接缝；矩形间强制 `padding + 2*extrude` 间距 |
| POT / 方形 | `pot=1`、`square=1` | 满足 GPU 约束的 2 的幂或正方形尺寸 |

建议流程：先按渲染层/材质分组输入，开启 `trim` 与 `dedup`，用
`maxrects-bssf` + `height`/`area` 排序；有尺寸限制时开 `multi` 自动分页，
必要时开 `pot`、`square`、`allowRotate`；对需要双线性放大的像素边缘开
`extrude=1..2`。Lua/Wang 运行时通过 `alias` 复用同一帧矩形即可复用批次与纹理绑定。

## 帧动画合成 / 拆解

- `ComposeAnimation(frames: List<FrameRgba>, fps, columns, padding)`：把有序帧
  合成为水平条带或网格 sheet，自动 trim，写入 `blackengine.atlas/1` 动画元数据
  （`fps`、`durationTicks = round(60*n/fps)`、`loop`、`columns`、连续 `order`）。
- `SliceAnimation(sheet: VfxRgba, metaJson)`：按 `order` 逐帧提取，并按
  `src_x/src_y` 还原 trim 偏移与旋转，返回与输入一致的 RGBA 帧。
- `UnpackFrame(atlasMeta, sheetRgba, frameName)`：单帧提取（支持 trim、rotate、
  extrude、alias），用于图集反查与动画回放。

## 命令

```powershell
# 内置示例目录概览 / 重新烘焙（仅 editor/atlas-assets）
pwsh -NoProfile -File ./tools/atlas-studio.ps1 -Action list
pwsh -NoProfile -File ./tools/atlas-studio.ps1 -Action bake

# 从精灵清单打包（内置示例名、sample 字段、file PNG 路径或显式 w/h）
pwsh -NoProfile -File ./tools/atlas-studio.ps1 -Action pack `
    -InputFile build/atlas-studio-gate/input.json -Out build/packed -Width 256 -Padding 2

# DC 优化静态图集（支持 -Multi -Pot -Square -Extrude -NoRotate -NoTrim -NoDedup）
pwsh -NoProfile -File ./tools/atlas-studio.ps1 -Action optimize `
    -InputFile build/atlas-studio-gate/input.json -Out build/opt `
    -Width 512 -Height 512 -Algorithm maxrects-bssf -Sort height -Pot -Extrude 2

# 校验 / 预览 / TexturePacker 兼容导出
pwsh -NoProfile -File ./tools/atlas-studio.ps1 -Action validate -File build/opt/atlas.json
pwsh -NoProfile -File ./tools/atlas-studio.ps1 -Action preview `
    -File build/opt/atlas.json -AtlasPng build/opt/atlas.png -Out build/preview.png -Scale 2
pwsh -NoProfile -File ./tools/atlas-studio.ps1 -Action export-meta `
    -File build/opt/atlas.json -Out build/tp-hash.json -MetaFormat hash

# 帧动画合成与拆解（像素级往返）
pwsh -NoProfile -File ./tools/atlas-studio.ps1 -Action compose-anim `
    -InputFile build/atlas-studio-gate/anim-input.json -Out build/anim -Fps 12 -Columns 2
pwsh -NoProfile -File ./tools/atlas-studio.ps1 -Action slice-anim `
    -File build/anim/anim.json -AtlasPng build/anim/anim.png -Out build/sliced
```

输入清单格式：

```json
{"format":"blackengine.atlas-input/1","sprites":[
  {"name":"tile_grass"},
  {"name":"my_icon","sample":"ui_coin"},
  {"name":"from_file","file":"path/to/sprite.png"},
  {"name":"generated","w":48,"h":16,"tags":"ui,icon"}
]}
```

动画输入使用 `format:"blackengine.atlas-anim-input/1"` 与 `frames` 数组。

## 验收证据（headless）

```powershell
./../wang/target/release/wang check src/editor/AtlasStudio.wang --ownership
./../wang/target/release/wang check src/tools/AtlasStudioTool.wang --ownership
./../wang/target/release/wang check tests/AtlasStudio.test.wang --ownership
./../wang/target/release/wang test tests/AtlasStudio.test.wang --strict -j 1
./../wang/target/release/wang test tests/AtlasStudio.test.wang --strict --native -j 1
pwsh -NoProfile -File ./tools/test-atlas-studio.ps1
```

结果：3 个文件 `ownership: ok`；VM `21 passed, 0 skipped, 0 failed`；
native `21 passed, 0 failed, 0 unsupported`；CLI 门禁输出
`{"ok":true,"group":"AI","ownership":3,"vm":21,"native":21,"samples":34,
"frames":71,"palettes":5,"bakedPngs":10,"optimizedPages":4,"dedupSaved":1,
"animationFrames":4,"runtimeBoundary":true}`。PNG 签名、字节确定性、
TexturePacker Hash/Array 结构、旋转/裁剪/扩边往返与 `assets/` 路径拒绝均已验证。
