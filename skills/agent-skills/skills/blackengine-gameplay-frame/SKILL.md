---
name: blackengine-gameplay-frame
description: 开发 BlackEngine GPU 实战玩法工程：2D 生存竞技场与 3D 浮空遗迹、gameplay.wang、Session 帧接口 v2（FrameApiVersion=2、frame/sprites 原位更新 poses/info/batch）、输入位掩码、Live 资源热更、模块打包（modules init/plan/build/verify）。用于玩法循环、Frame API 升级、GPU 工程构建。
license: MIT
metadata:
  author: neko233-com
  version: "0.1.0"
---

# BlackEngine GPU 玩法与帧接口 v2

**Related skills:** `blackengine-project-setup`、`blackengine-wang-patterns`、`blackengine-input`、`blackengine-platform-export`、`blackengine-testing`。

GPU 实战工程与普通模板的区别：玩法源码在 `src/` 由 Wang 驱动，资源来自工程资源图，`tools/player.ps1 <target> -Project <dir>` 构建原生/Web 玩家。普通 `-Graph` 只含场景数据，不能替代 `-Project`。

## 1. 两种 GPU 模板

| 模板 | 入口 | 读取 | 说明 |
| --- | --- | --- | --- |
| 2D 生存竞技场 | `src/main.wang` 模拟；`src/gameplay.wang` 的 `frame`/`sprites` | `s.info`（68 float）、`s.batch`（每实例 8 float） | 自动攻击、经验宝石、升级三选一 |
| 3D 浮空遗迹 | `src/Demo3d.wang` 模拟；`src/gameplay.wang` 的 `frame` | `s.poses`（68 float） | 主场景 + actor 槽 1–16，目标 2–4 |

- 新建时加 `-ScenePreset gameplay`（见 `blackengine-project-setup`）。
- `blackengine.project.json` 的 `gameplay` 声明了入口却缺文件时，Build/Play 直接拒绝，不回退到软件演示。
- 外观改图集（`assets/sprites.png` / `assets/sprites-night.png`，512×512 RGBA8 单层 BTX1）或场景节点；玩法改 `src/`。位移来自 Wang 时不要重复烘入场景坐标。

## 2. Frame API v2（必须遵守）

新工程在 `src/gameplay.wang` 声明：

```wang
pub fn FrameApiVersion() -> int64 { return 2; }
```

```wang
import "gameplay.wang" as play;
@Version("1")

fn Sample() {
    let s = play.start(1);
    let readout = s.info;
    play.frame(s, 0, 0);
    let before = readout.Get(4);
    play.frame(s, 8, 2);
    Assert(readout.Get(4) > before);
    play.sprites(s, 1920, 1080);
    Assert(s.batch.Len() % 8 == 0);
}
```

| 操作 | 调用 | 读取（同一 Session 实例） |
| --- | --- | --- |
| 3D 移动、视角、重置 | `play.frame(s, ticks, keys)` | `s.poses`，68 个 float |
| 2D 移动、状态、重置 | `play.frame(s, ticks, keys)` | `s.info`，68 个 float |
| 2D 生成精灵 | `play.sprites(s, width, height)` | `s.batch`，每 8 个 float 一项 |

- 缓冲归 Session 所有，`frame`/`sprites` **原位更新**；调用后从同一个实例读取，可在下次调用前保留局部引用。
- 每次调用后读完本帧数据；不要跨 Session 共享引用；需要历史值时显式复制所需标量。
- 旧工程返回列表（`let f = play.frame(...)`）在严格检查下触发 `E_BORROW_ESCAPE`。升级：新建同类型临时工程对照 `src/gameplay.wang`，把玩法逻辑保留在原状态更新位置，改为先调用再从会话字段读取，并更新自有测试/扩展；保留应用 ID、资源与 GUID。
- v1 列表返回接口与 v2 不能混用；导出/宿主按 `stage-game.ps1` 识别 `FrameApiVersion()`。

## 3. 输入契约

- `frame(session, ticks, keys)`：宿主 60 Hz 固定步，单次 `ticks` 0–8，`keys` 0–255 位掩码。
- 输入位：左/右/上/下 = 1/2/4/8；西键 X 或 LB = 16；北键 Y 或 RB = 32；南键 A = 64；Start + Back 同按 = 128（重置，只响应按下沿）。
- 2D：升级选 16/32/64；3D：16 左环绕、32 右环绕、64 拾取。
- 手柄改键：工程根 `gamepad.settings.json`（`be.gamepad/1`，≤4096 字节，字段见 `docs/player-gamepads.md`）；改动后需重新构建，不进资源热更。
- 键盘、触控、手柄按位或合并；相反方向同时置位交由玩法解释。回放和实时走同一输入入口。

## 4. 资源、设置与 Live

- `game.settings.json`：`speed` 1–4（整倍率）、`palette` 0=default / 1=night；`Session.speed` 为 int64，命令行 `-AssetGroup` 优先。
- 运行中改倍率/配色：用 Editor `inspect game` + `preview/patch --expect`（见 `blackengine-editor-agent`）；只改这几项无需重下资源块。
- `tools/live-graph.ps1 -Project <p> -Launch` 启动 Live：只重载资源；改 `src/*.wang` 代码需重启（可信开发会话可用 `tools/live-graph.ps1 -Project <p> -Launch -WatchCode` 做兼容方法热替换，仅限开发预览）。
- 资源依赖用 `tools/read-graph.ps1 assets/game.graph.json -Impact <group>` 定位。

## 5. 构建与模块打包

```powershell
pwsh -NoProfile -File tools/templates.ps1 -Action Create -Id demo3d -ScenePreset gameplay -Project $p
pwsh -NoProfile -File tools/templates.ps1 -Action Test -Project $p
pwsh -NoProfile -File tools/be.ps1 modules init $p
pwsh -NoProfile -File tools/be.ps1 modules plan $p high web
pwsh -NoProfile -File tools/be.ps1 modules build $p (Join-Path $p 'build/first-wbc') high web
pwsh -NoProfile -File tools/be.ps1 modules verify (Join-Path $p 'build/first-wbc')
pwsh -NoProfile -File tools/player.ps1 windows -Project $p -VerifyInstall
pwsh -NoProfile -File tools/player.ps1 android -Project $p
pwsh -NoProfile -File tools/player.ps1 web -Project $p
pwsh -NoProfile -File tools/player.ps1 ios -Project $p
```

- `modules init` 只用于尚无 `game.modules.json` 的工程；`build` 每次选新输出目录；`verify` 校验 WBC 模块包。
- 玩家入口按模块裁切：`docs/player-modules.md`、`be modules plan|verify`。

## 6. 常见错误

| 现象 | 原因与处理 |
| --- | --- |
| `E_BORROW_ESCAPE` 在旧工程测试中 | 旧列表返回接口；按上节迁移到 Frame API v2 |
| `gameplay entry missing` 类错误 | `blackengine.project.json` 声明了 `gameplay` 但入口文件不存在；补文件或移除声明 |
| 改了 `src/*.wang` 但 Live 没变 | 普通 Live 不热更代码；重启或仅开发期用 `-WatchCode` |
| 改了 `gamepad.settings.json` 未生效 | 需停止预览并重新构建 |
| 模块 `verify` 失败 | 缺锁 / 被裁模块仍被引用 / 候选与基础包不兼容；读 JSON 错误项 |
| 只传 `-Graph` 构建后没有玩法 | 改为 `-Project` |

## 7. 验证清单

- [ ] `templates.ps1 -Action Check` 与 `-Action Test` 通过（VM + native）。
- [ ] `FrameApiVersion()` 与读取字段一致（2D 看 `info`/`batch`，3D 看 `poses`）。
- [ ] 触发一次真实拾取/得分/重置路径，而不是只看编译通过。
- [ ] 目标平台构建与读回按 `blackengine-platform-export` 记录；未实测项明确列出。
- [ ] 涉及 `game.settings.json` / 图集 / 场景时，`read-graph.ps1 -Impact` 确认影响面。

## 引擎文档

`docs/frame-api.md`、`docs/project-gameplay.md`、`docs/sprite-gameplay.md`、`docs/player-gamepads.md`、`docs/live-game-settings.md`、`docs/native-gameplay-reload.md`、`docs/player-modules.md`、`tools/test-gameplay.ps1`、`tools/test-sprites.ps1`。
