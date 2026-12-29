# 玩法帧接口 v2

从 BlackEngine 0.4.2 创建的 2D 和 3D `gameplay` 工程在 `src/gameplay.wang` 中声明 `pub fn FrameApiVersion() -> int64 { return 2; }`。每个 `Session` 持有自己的帧数据。`frame` 和 `sprites` 原位更新，调用后从同一个实例读取。这样可以保留上一帧取得的局部引用，避免每帧复制整个数组。

## 新建工程并离线检查

以下命令在解压的 Full 目录或源码仓库运行。使用 pwsh 7.7+，选一个尚不存在的项目目录。把 `demo3d` 改为 `demo2d` 可创建精灵工程。

```powershell
$game = Join-Path $HOME 'BlackEngine/Projects/练习场'
$templates = './tools/templates.ps1'
& $templates -Action Create -Id demo3d -ScenePreset gameplay -Project $game
& $templates -Action Check -Project $game
& ./tools/be.ps1 editor inspect $game agent
& ./tools/be.ps1 modules init $game
& ./tools/be.ps1 modules plan $game high web
$out = Join-Path $game 'build/first-wbc'
& ./tools/be.ps1 modules build $game $out high web
& ./tools/be.ps1 modules verify $out
```

`init` 只用于还没有 `game.modules.json` 的工程。每次 `build` 选新的输出目录，内容相同的 WBC 可复用内部缓存。`verify` 校验玩法模块包。构建后的文件和兼容性预检见[模块清单](player-modules.md)。Web 目标字节码的检查不包含浏览器、窗口和 GPU 运行。

## 调用方怎么改

| 操作 | 更新 | 在 Session 上读取 |
|---|---|---|
| 3D 移动、视角、重置 | `play.frame(s, ticks, keys)` | `s.poses`，68 个浮点数 |
| 2D 移动、状态、重置 | `play.frame(s, ticks, keys)` | `s.info`，68 个浮点数 |
| 2D 生成精灵 | `play.sprites(s, width, height)` | `s.batch`，每 8 个浮点数一项 |

以 2D 为例。已有的 `readout` 始终指向这个实例的缓冲。需要保存某一帧历史值时，显式复制需要的标量。

```wang
import "gameplay.wang" as play;
@Version("1")

fn Sample() {
    const s = play.start(1);
    const readout = s.info;
    play.frame(s, 0, 0);
    const before = readout.Get(4);
    play.frame(s, 8, 2);
    Assert(readout.Get(4) > before);
    play.sprites(s, 1920, 1080);
    Assert(s.batch.Len() % 8 == 0);
}
```

## 升级旧工程

安装新版本不会改写已有工程。旧模板把 `Session` 的列表直接返回给调用者，严格检查可能报告 `E_BORROW_ESCAPE`。先创建同类型的临时新工程，对照 `src/gameplay.wang`，把本项目的玩法逻辑保留在原有状态更新位置。将 `const f = play.frame(...)` 调整为先调用 `play.frame(...)`，再从表中的字段读取。同步调整自有测试、扩展和调用方。保留游戏的应用 ID、资源、场景与 GUID。评估通过后再更新项目的玩法源码，重新生成模块包和首发清单。

`stage-game.ps1` 按暂存源码里的接口版本生成入口。没有版本声明的项目继续选择原有的列表返回约定。旧版 WValue 导出器要求列表返回，不能直接消费 v2。需要该导出链的工程应先保留现有入口并单独验收目标宿主。v2 的实测范围是 Wang VM、原生无窗口 Player 入口和 WBC 模块。Windows、Apple 移动端、WebGPU 前台及实体输入需另验。

## 源码仓复验

```powershell
pwsh -NoProfile -File ./tools/test-templates.ps1 -ModulePlayer demo3d
pwsh -NoProfile -File ./tools/test-templates.ps1 -ModulePlayer demo2d
```

两条命令在临时工程中验证实例隔离、移动、重置和原始引用的可见性。2D 同时检查 HD 精灵批次。发布目录离线测试入口见[桌面发行](desktop-distribution.md)。
