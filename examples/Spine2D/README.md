# Spine2D

在 Apple Silicon Mac 上从 BlackEngine 仓库根目录运行。首次运行用仓库内的 `assets/sprites.png` 创建本地角色和图集，后续运行保留已选模型。准备好 Wang Release 和编辑器锁定的 wang-gui 后可离线运行。

```sh
../wang/target/release/wang run tools/be.wang -- prepare-spine
../wang/target/release/wang run examples/Spine2D/Main.wang
../wang/target/release/wang run tools/be.wang -- spine arena examples/Spine2D
```

WASD 移动，Q 切换着色器，1、2、3 切换弹道，N 切换动作，R 重开，Esc 退出。左下角只有一个主播位。角色支持对应的皮肤和附件时，C 换装，E 眨眼，M 切换口型。

游戏使用仓库里的 [PresenterArena](../../editor/src/PresenterArena.wang)、[Arcade2D](../../src/game/Arcade2D.wang) 和 [Spine 文件适配器](../../src/lib/spine/Runtime.wang) 和 [BlackEngine-Spine2D](https://github.com/neko233-com/BlackEngine-Spine2D)。可以通过 [导入命令](../../docs/Spine.md) 选择自己的 JSON 或 SKEL 模型。

## 双角色代码验证

[Actors.wang](Actors.wang) 在同一进程分别更新两个角色，检查风力、旋转、换装、表情和语音口型。以下命令使用本地的 Celestial Circus 和 Mix-and-match 4.3 导出，各自的 ATLAS 和 PNG 页与骨架放在同一目录。

```sh
../wang/target/release/wang run tools/be.wang -- spine import examples/Spine2D examples/Spine2D/art/mix-and-match-pro.skel --name Host --skin full-skins/girl --skin hair/blue --animation idle
../wang/target/release/wang run tools/be.wang -- spine import examples/Spine2D examples/Spine2D/art/celestial-circus-pro.skel --name Artist --animation swing
../wang/target/release/wang run examples/Spine2D/Actors.wang
```

原始美术放在 `examples/Spine2D/art/`。Git 会忽略该目录、导入结果、当前选择、生成模块、截图和日志。导出时使用 `examples/Spine2D/build/` 下的新目录。

切回内置角色时运行

```sh
../wang/target/release/wang run tools/be.wang -- spine select examples/Spine2D Companion --animation idle
```
