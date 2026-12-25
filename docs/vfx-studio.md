# VFX Studio：内置 2D / 3D VFX 创作工具（AI 分组）

实现：`src/editor/VfxNaming.wang`、`src/editor/VfxTextures.wang`、
`src/editor/VfxStudio.wang`、`src/editor/Editor.wang`（`EditorVfx*` API）、
`src/tools/VfxStudioTool.wang`、`tools/vfx-studio.ps1`。
标签与分组见 [`tools/plugin-tags.csv`](../tools/plugin-tags.csv) 的 `AI` 组。

## 命名规范（强制）

| 名称 | 空间 | 典型用途 |
|---|---|---|
| `vfx_world_{module}_{unique}.prefab` | 3D 世界 | 命中火花、爆炸、冲击环、斩击、魔法阵、雨雾 |
| `vfx_ui_{module}_{unique}.prefab` | UI / Canvas | 金币爆散、升级光环、点击波纹、掉落星、爱心、增益 |

- `{module}`：小写 `[a-z][a-z0-9_]{0,31}`，首尾不是下划线，不出现连续下划线。
- `{unique}`：小写字母数字 `[a-z0-9][a-z0-9]{0,31}`（不含下划线）。
- 以**最后一个下划线**切分模块与唯一名，解析无歧义。
- `Decode` 拒绝文件名与 `name` 字段不一致的文档；`Save` 同样强制路径符合规范。
- 推荐目录：`assets/vfx/{world|ui}/{module}/{file}`。

## 内置纯 Editor 贴图库（不进运行时包）

`editor/vfx-assets/` 含 96 张程序化确定性 RGBA 精灵表与 12 份预设 `.prefab`：

- 12 个家族 × 8 个变体：`glow`、`spark`、`smoke`、`ring`、`flare`、`shard`、
  `ribbon`、`noise`、`slash`、`magic`、`drop`、`ui`。
- 单张或多帧 flipbook（1/4/8 帧），`add` 或 `alpha` 混合，`world`、`ui` 或
  `both` 空间；每张带内容哈希与标签，便于按 `family`/`space`/关键词检索。
- 这些贴图只存在于 `editor/`，任何 Player 打包流程（只拷贝工程 `assets/` 和
  已选编译模块）都不会把它们带入运行时。
- 导出到工程时，引用的内置贴图会被烘焙为工程本地
  `assets/vfx/textures/<id>.png`，并改写 prefab 引用；若仍有
  `vfx_tex_*` 或 `editor/vfx-assets/` 引用，`RuntimeBoundary` 返回 `false`，
  导出被拒绝。

## 常用命令

```powershell
# 列出 / 检索内置贴图（CSV 标签体系见 docs/plugin-tags.md）
pwsh -NoProfile -File ./tools/vfx-studio.ps1 -Action list -Category glow
pwsh -NoProfile -File ./tools/vfx-studio.ps1 -Action list -Query arcane

# 重新烘焙纯 Editor 内置库（96 张 PNG + 12 份预设）
pwsh -NoProfile -File ./tools/vfx-studio.ps1 -Action bake

# 新建预设并导出到工程（同时烘焙贴图）
pwsh -NoProfile -File ./tools/vfx-studio.ps1 -Action new `
    -Space world -Module combat -Unique hitspark -Preset hitspark -Project ./MyGame
pwsh -NoProfile -File ./tools/vfx-studio.ps1 -Action new `
    -Space ui -Module hud -Unique coinburst -Preset coinburst -Project ./MyGame

# 仅写 editor-only 草稿
pwsh -NoProfile -File ./tools/vfx-studio.ps1 -Action new `
    -Space ui -Module hud -Unique testburst -Preset coinburst -Draft

# 校验命名与引用边界 / 渲染确定性预览 / 导出已有草稿
pwsh -NoProfile -File ./tools/vfx-studio.ps1 -Action validate -File <prefab>
pwsh -NoProfile -File ./tools/vfx-studio.ps1 -Action preview -File <prefab> -Out build/preview.png -Tick 12
pwsh -NoProfile -File ./tools/vfx-studio.ps1 -Action export -File <prefab> -Project ./MyGame
```

## 文档格式

`blackengine.vfx-prefab/1` JSON：`name`、`space`、`module`、`unique`、
`duration_ticks`、`loop`、`seed`、`capacity`、`layers[]`。每层包含
`texture`、`blend`、`count`、`life_ticks`、`speed`、`spread`、`gravity`、
`size`、`color_start`、`color_end`、`delay_ticks`、`repeat_ticks`、
`offset_x/y/z`、`alpha`。预览用 `packages/vfx` 的固定 tick 确定性粒子池
驱动，相同输入与 tick 得到相同帧哈希。

## Headless 验证

```powershell
pwsh -NoProfile -File ./tools/test-vfx-studio.ps1
```

覆盖 6 个 Wang 模块严苛所有权检查、VM 5/5 与 native 5/5、96 张 PNG 头与
12 份预设命名、世界/UI 命名拒绝、导出 `runtimeBoundary=true`、预览确定性与
动画变化、运行时源码无 `editor/vfx-assets/` 引用。

Windows / Linux 宿主：未验证。
