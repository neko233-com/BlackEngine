---
name: blackengine-art-spec
description: BlackEngine 美术资源规范与尺寸大纲：命名 img_{业务模块}_{uid}（拼 Prefab 的部件）、bg_{业务模块}_{uid}.png（背景）、icon_{业务模块}_{uid}.png（动态加载资源）；强制维护工程级美术尺寸规范大纲（ART_SPEC.md + art.spec.json），覆盖尺寸档位、目录/格式、九宫格与锚点、透明与安全边、PSD→Prefab、图集/压缩、GUID 与外包验收，避免随意出资源。用于制作、外包、导入、评审任何 2D/UI/图标/背景/贴图资产。
license: MIT
metadata:
  author: neko233-com
  version: "0.1.0"
---

# BlackEngine 美术规范与尺寸大纲

**Related skills:** `blackengine-ui`、`blackengine-rendering`、`blackengine-project-setup`、`game-creator`、`chinese-game-copy`。

适用：任何 2D/UI 图标、背景、Prefab 拼图、特效序列、模型贴图。**先有大纲，再有资源**：没有登记进工程 `art.spec.json` 的资产不允许进仓库或被代码引用。

## 1. 开工先读

| 文件 | 内容 |
| --- | --- |
| 工程 `ART_SPEC.md` | 人读的美术规范大纲（目标画布、色板、尺寸档位、例外、风格锚点） |
| 工程 `art.spec.json` | 机器可校验的资产登记表（模板见 `assets/art.spec.template.json`） |
| `assets/**/*.meta` | 资源 GUID 侧车（由 `be asset ensure` 维护，**不手改**） |
| 引擎 `docs/psd.md`、`docs/asset-guid.md`、`docs/atlas-pack.md`、`docs/atlas-studio.md`、`docs/texture-pack.md`、`docs/ui-presets.md`、`docs/display-profile.md` | 引擎能力与限制 |

工程还没有 `ART_SPEC.md` / `art.spec.json` 时，**先把大纲建起来**（复制 `assets/ART_SPEC.template.md` 与 `assets/art.spec.template.json` 并按项目填写），再出图。

## 2. 命名硬规则（三类，不可变 id）

| 前缀 | 用途 | 文件示例 | 约束 |
| --- | --- | --- | --- |
| `img_{业务模块}_{uid}` | **拼 Prefab 的部件/图层**（前景、装饰、分件） | `img_battle_001.png` | 每个 id 对应 Prefab 的一个部件/槽位；登记原生 W×H、锚点、是否九宫格 |
| `bg_{业务模块}_{uid}.png` | **背景**（场景/界面底层画面） | `bg_main_001.png` | 与目标画布同尺寸；不透明底；关键内容留安全边 |
| `icon_{业务模块}_{uid}.png` | **动态加载资源**（道具/技能/货币/入口图标等） | `icon_shop_001.png` | 主源 256×256 透明底；登记加载场景与槽位；不手动放大派生图 |

- `{业务模块}`：小写 ASCII `[a-z0-9]+`（单段，不带连字符/下划线，如 `battle`、`shop`、`inventory`、`lobby`）。
- `{uid}`：`[a-z0-9]+`，**一次分配永久不变、不复用**；同一模块内递增或语义缩写均可，但必须在大纲登记。
- 文件名主体必须等于完整 id（含前缀），扩展名 `.png`；全部小写，无中文、空格、括号、日期、`final`、`v2`、`新`、`副本`。
- 新版本/改图用**同一个 id 覆盖**（保留 id 与大纲要改的尺寸登记）；需要并存旧版时分配新 uid，旧 uid 不回收。
- 其它扩展前缀（如 `tex_`、`fx_`、`font_`）**必须先更新 `ART_SPEC.md` 大纲并评审通过**后才可启用；禁止临时造前缀。
- 代码/配置只能引用 **id**（或登记表里的 id 字段），不得写裸文件名做分支。

## 3. 尺寸规范大纲（必须持续维护）

`ART_SPEC.md` 至少写清：目标画布与方向、色板 token、每类的允许尺寸档位、安全边、例外清单、风格参考与验收人。`art.spec.json` 登记每个已交付/计划中的资产（字段见模板）。

默认档位（项目覆盖必须写进大纲，未登记的尺寸视为违规）：

| 类别 | 基准尺寸 | 允许档位（默认） | 说明 |
| --- | --- | --- | --- |
| 画布 | 1920×1080（FHD，默认横屏） | 1280×720 / 1920×1080 / 2560×1440 / 3840×2160；竖屏 `-Portrait` 1080×1920 | 整组资产按同一基准等比出；不得单张随机改比例 |
| `bg_` 背景 | 与画布同尺寸 | 1920×1080（或项目声明的 1.333×/2× 档） | 不透明底 PNG；主体/可交互信息距边 ≥5% 安全边 |
| `img_` Prefab 部件 | 按 Prefab 原生像素 1:1 | 每个 id 在大纲登记 W×H；HD 按整倍率（2×）成套导出 | 登记 `anchor`/`pivot`；九宫格部件登记 `slice` 四边距 |
| `icon_` 动态图标 | 256×256（透明底） | 256 / 128 / 64 / 32（由工具等比缩小） | 主体距边 ≥8%；32×32 仍可辨识；禁止小图放大 |
| 贴图 `tex_`* | 512/1024/2048（2 的幂） | 需大纲登记；单边 ≤4096 | 压缩格式按目标设备选择（见 `docs/texture-pack.md`） |
| 序列帧/FX* | 需大纲登记 | 单帧 ≤1024；合图 ≤2048 | 先定帧数与图集布局，再出图 |

\* 可选前缀，启用前先更新大纲。

**例外流程**：确实需要非标准尺寸 → 先在 `ART_SPEC.md` 写明（id、尺寸、原因、使用画面、影响）→ 评审通过 → 在 `art.spec.json` 的 `exceptions` 登记 `approved: true` → 再出图。禁止“先出图再补登记”。

## 4. 目录、格式与导入

推荐目录（可按项目现有布局，但必须在大纲与登记表一致）：

```text
assets/art/bg/              bg_{module}_{uid}.png
assets/art/img/{module}/    img_{module}_{uid}.png
assets/art/icon/{module}/   icon_{module}_{uid}.png
assets/art/tex/             tex_{module}_{uid}.png
assets/art/fx/              fx_{module}_{uid}.png
data/art/art-map.json       可选：id → 文件路径/分组/加载场景
```

- PNG：8 位 RGBA（图标/部件）或 RGB（不透明背景）；透明区不要留半透明脏边；不使用未约定的 JPG/WebP 作为默认交付。
- 导入后运行 `pwsh -NoProfile -File <engine>/tools/be.ps1 asset ensure <project>` 生成/核对 `.meta` GUID 侧车；重命名/移动走 `be asset rename|move|verify`，**不手改 GUID**。
- PSD 分层稿用 `pwsh -NoProfile -File <engine>/tools/import-psd.ps1 -Psd <file.psd> -OutDir <dir>` 生成 Prefab 描述符与去重 PNG（`docs/psd.md`）；输出走新目录，不覆盖已有资产。
- 图集/压缩：`tools/atlas-studio.ps1`、`tools/atlas-pack.ps1`、`be cui texture <png> <astc|bc1|etc2|bc7> <out.ktx>`；目标设备不支持的格式必须显式报错，不静默降级。
- UI 摆放与控件尺寸按 `blackengine-ui`；Prefab 组合走 `be editor inspect/preview/patch` 或 `be agent`。

## 5. 外包与验收

- 外包清单模板：`assets/ART_OUTSOURCING.template.md`。每项写 id、用途（拼哪个 Prefab/哪个界面）、使用画面与场地、尺寸、参考、状态 `[ ]` / `[x]`。
- `[x]` **只是备注交付完成**，不等于引擎验收通过；仍需核对：命名与登记、尺寸与大纲、透明边与安全边、GUID、Prefab 装配、目标分辨率截图。
- 校验工具（随技能附带，pwsh 7）：

```powershell
pwsh -NoProfile -File <skill>/scripts/check-art-spec.ps1 -Project <project>
```

检查：`art.spec.json` 结构、id 命名与类别前缀、文件路径/重名、允许尺寸或已批准例外、文件存在、PNG 像素尺寸与登记一致。失败退出码 1 并列出错误。

## 6. 红线

- 不允许没有 id、没有登记、没有大纲依据的资源进仓库。
- 不允许把同一张图复制成多个随意命名的“新图”；不允许修改既有 id 的含义或复用旧 uid。
- 不允许把 UI 控件坐标写死在单一分辨率；背景/图标按项目画布与档位出，不靠运行时拉伸掩盖。
- 不允许在代码里散写颜色值/尺寸魔法数：颜色走主题/色板 token，尺寸走大纲与登记表。
- 不允许用占位假图冒充最终资产；占位必须在 `art.spec.json` 标 `placeholder: true` 与 `[ ]`。
