---
name: blackengine-project-setup
description: 创建、检查并理解 BlackEngine 工程：模板（demo2d/demo3d）、blackengine.project.json、player.settings.json 身份、game.settings.json、目录结构、Check/Test/Build/Play 命令与工具链解析。用于新建工程、接手工程、改工程配置或准备构建环境。
license: MIT
metadata:
  author: neko233-com
  version: "0.1.0"
---

# BlackEngine 工程搭建

**Related skills:** `blackengine-gameplay-frame`（GPU 实战工程）、`blackengine-editor-agent`（改场景/设置）、`blackengine-testing`（验收）、`blackengine-platform-export`（打包）。

BlackEngine 是纯 Wang 引擎。工程源码在 `src/`，资源与场景数据在 `assets/`，构建产物在工程内 `build/` 或引擎 `dist/projects/<applicationId>/<target>/`。不要在工程里引入 C#/C++ 脚本或第二套引擎运行时。

## 1. 先读现场

接手任何工程先读：

| 文件 | 作用 |
| --- | --- |
| `AGENTS.md` | 工程/模板约定，优先级最高 |
| `blackengine.project.json` | 模板 ID、版本、相对入口、`scene`、`gameplay` 声明 |
| `game.settings.json` | 桌面/GPU 游戏设置（`speed` 1–4、`palette` 0=default / 1=night） |
| `player.settings.json` | 应用身份 `applicationId` 与版本；`applicationId` 不得由文件夹名或标题推导 |
| `src/` | 玩法与入口源码；`src/gameplay.wang` 存在表示 GPU 玩法工程 |

```powershell
pwsh -NoProfile -File <engine>/tools/templates.ps1 -Action Info -Project <project>
```

`Info` 返回紧凑 JSON 摘要，比通读全部文件省上下文。检查磁盘修订后再写文件。

## 2. 新建工程（目标不存在，父目录存在）

在 `<engine>` 根目录用 pwsh 7.7+：

```powershell
pwsh -NoProfile -File tools/templates.ps1 -Action List
$p = Join-Path (Split-Path (Get-Location).Path) 'MyGame'
pwsh -NoProfile -File tools/templates.ps1 -Action Create -Id demo3d -ScenePreset gameplay -Project $p
pwsh -NoProfile -File tools/templates.ps1 -Action Check -Project $p
pwsh -NoProfile -File tools/templates.ps1 -Action Test -Project $p
```

- `-Id demo2d | demo3d`；`-ScenePreset behavior`（默认）/ `models` / `gameplay`。
- `List` 与 `Create` 不调用 Git、Wang、npm 或网络；`Create` 只复制 `templates/sources/<id>.sha256` 清单列出的字节并校验 SHA-256。
- 目标目录已存在、父目录缺失、嵌套工程、链接父目录都会拒绝。
- 模板源码有审核过的版本 pin（`templates/catalog.json` + `templates.ps1` 内 `$pins`）。不要手改生成物或往清单外添文件。

## 3. 目录与职责

- 工程配置：`blackengine.project.json`、`game.settings.json`、`player.settings.json`。
- 美术/音频先从 `blackengine-art-spec`、`blackengine-audio-spec` 建规范大纲（`ART_SPEC.md` / `art.spec.json`、`AUDIO_SPEC.md` / `data/audio/{bgm,voice,sfx}.json`），再出资源；Demo 音频只用配置表 id 占位，不合成假音频。

```text
AGENTS.md                 工程约定
ART_SPEC.md / art.spec.json   美术规范大纲与资产登记（模板见技能）
AUDIO_SPEC.md             音频规范大纲（模板见技能）
data/audio/               bgm.json / voice.json / sfx.json 三张音频配置表
blackengine.project.json  工程清单（模板、入口、scene、gameplay）
game.settings.json        游戏设置（仅特定字段可热更）
player.settings.json      应用 ID / 版本（身份，只读审查）
assets/                   场景、图集、模型、音频、数据
  main.scene              主场景（be.scene/1，BE2 是烘焙产物，不手改）
  game.graph.json         资源图（分组、共享依赖、热更）
  gamepad.settings.json   可选：手柄改键
src/                      入口与玩法（main.wang / gameplay.wang / Demo3d.wang ...）
tests/                    @Test 用例与回放夹具
build/                    生成物，不入库
```

- 逻辑在 `src/`（Wang）；平台宿主单独负责窗口、图形 API、输入、资源验证与签名。
- `assets/**/*.meta` 是资源 GUID 侧车；迁移/重命名用 `be asset` 的 CLI，不手改 GUID。
- `wang.toml` / `wang.lock` 声明 Wang 包依赖；可选库用 `be package plan <project> <alias...>` 预览增量。

## 4. 常用命令（均在 BlackEngine 根目录运行）

| 目的 | 命令 |
| --- | --- |
| 列出/创建模板 | `pwsh -NoProfile -File tools/templates.ps1 -Action List` / `-Action Create -Id demo2d -ScenePreset gameplay -Project <新路径>` |
| 工程摘要 | `pwsh -NoProfile -File tools/templates.ps1 -Action Info -Project <p>` |
| 源码检查 | `pwsh -NoProfile -File tools/templates.ps1 -Action Check -Project <p>` |
| 离线回放三张 PNG | `pwsh -NoProfile -File tools/templates.ps1 -Action Replay -Project <p>` |
| 解释器 + native 测试 | `pwsh -NoProfile -File tools/templates.ps1 -Action Test -Project <p>` |
| 选端构建/运行/验证 | `pwsh -NoProfile -File tools/player.ps1 <target> -Project <p>` |
| 编辑器与 Agent 检查 | `pwsh -NoProfile -File tools/be.ps1 editor inspect <p> agent` |
| 环境与能力自检 | `pwsh -NoProfile -File tools/be.ps1 status` |
| 开工同步与影响分析 | `pwsh -NoProfile -File tools/be.ps1 dev` |

只对可信工程执行 `Test` / `Build` / `Play`。`Check` 通过不代表已运行游戏。

## 5. 工具链与版本

- **pwsh 7.7+**（Windows / macOS / Linux 一致；不切到 `powershell.exe` 或 `cmd`）。
- **Wang 编译器**：由 `scripts/guard.ps1` 的 `Get-Wang` 解析（`WANG_EXE` 或兄弟仓 `../wang/target/release/wang[.exe]`）。不要按 PATH 或 debug 目录另选编译器。
- 编辑器 GUI 依赖 `wang-gui`，通过 `editor/wang.toml` 的 Git 标签 + `editor/wang.lock` 锁定；缺缓存时运行 `pwsh -NoProfile -File tools/prepare-gui.ps1`。
- 首次直接用模板跑 `Test` 若缺依赖，按报错补齐（不要伪造通过）。

## 6. 易错点

- 不要凭 `-Graph` 只打包场景数据来替代 `-Project`；带玩法的工程必须传 `-Project`。
- 版本升级只通过受控模板/发行流程，不自动改写旧工程源码；旧 Frame API v1 工程按 `docs/frame-api.md` 迁移。
- 不要提交密钥、证书、`*.p12`、`.env`、应用商店凭据；`applicationId` 不是密文但必须稳定。
- 工程默认方向为 1920×1080 横屏，除非用户明确要求竖屏（`-Portrait`）或其他分辨率。
- 其他平台的默认入口与边界见 `blackengine-platform-export`。

## 引擎文档

`docs/projects.md`、`docs/project-identity.md`、`docs/frame-api.md`、`docs/demo-player.md`、`docs/project-gameplay.md`、`docs/sprite-gameplay.md`、`docs/fast-dev.md`。
