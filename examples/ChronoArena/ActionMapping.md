# 键盘与手柄动作

在仓根启动普通玩家。进入菜单后按 Enter 或手柄攻击键。弹反成功后连续按三次攻击键，可接追击、回斩和持续终结技。

```powershell
pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode play
```

| 逻辑动作 | 键盘 | 手柄位置 |
|---|---|---|
| MoveLeft / MoveRight / MoveUp / MoveDown | A / D / W / S | 十字键或左摇杆 |
| Attack | J | west 西键，另可用 lb 左肩 |
| Parry | K | east 东键 |
| Dodge | Space | north 北键，另可用 rb 右肩 |
| Slow | Q | south 南键 |
| Field | E | rt 右扳机 |
| Reset | R | 同一手柄同时按 Start 和 Back |
| Flash / Quit | F / Esc | 使用键盘 |

手柄方向取按键在面板上的位置。HUD 随设备切换，显示攻击、弹反等动作的主绑定。当前 macOS 玩家选择一个支持扩展布局的控制器。没有设备可用时可直接用键盘。已接入的手柄断开会暂停，重连后先松开再按。也可按 Esc 回菜单，使用键盘继续。

## 改键

可选的 `controls.json` 与玩家可执行文件同目录。开发目录为 `examples/ChronoArena/build/bin`。下面的命令在示例目录运行，首次安装[示例](controls.example.json)会交换 J 与 K、西键与东键，保留其他默认绑定。已有文件时请直接编辑。

```powershell
pwsh -NoProfile -File ./run.ps1 -Mode build
if (!(Test-Path ./build/bin/controls.json)) {
    Copy-Item ./controls.example.json ./build/bin/controls.json
}
pwsh -NoProfile -File ./run.ps1 -Mode play
```

配置使用两层对象，区分大小写，最大 4096 字节。使用字面量英文标识符，省略字段沿用默认值。最终绑定不得重复。错误配置会在打开窗口前报告原因并停止，移走文件后再次启动可恢复默认。历史回放固定使用出厂配置。

- `keyboard` 可用大写 A–Z 和 SPACE，F 和 ESC 固定。Flash、Quit 不可改。
- `gamepad` 可用 left、right、up、down、south、east、west、north、lb、rb、lt、rt、ls、rs、aimLeft、aimRight、aimUp、aimDown。左右肩被设为主键时取消对应的默认副绑定。手柄 Reset 固定为同一设备的组合键。
- 旧 `be.gamepad/1` 已映射八位掩码继续按原语义解码。它不表示弹反，也不会二次应用玩家的物理按钮配置。

## 采集与模拟

[ActionBindings](src/ActionBindings.wang) 为键盘和手柄各建一份公共 [ActionMap](../../src/input/Actions.wang)。[Session](src/Session.wang) 为同次采集赋同一序号。未经过模拟步的多个采样按到达顺序保留，每个输入 tick 消费最早的一组。同采样同动作只交付一次。

移动取当前按住状态，闪避保留按下瞬间的方向。用键盘 D 向右移动时可以按手柄北键向右闪避，反过来用手柄移动时也可以按空格闪避。闪避键所在设备有方向时优先用它，同时按下两边的闪避键则用键盘方向。手柄接入、换柄或恢复首帧不借用另一设备的方向。见[混合输入回放](tests/ActionRouter.test.wang)。

GameController 的非有限轴值和超出 −1 至 1 的轴值会将该轴归零，并取消该方向的迟滞保留。[轴回归及离线快照](tests/ControllerSource.test.wang)在 VM 与 native 验证了无效样本、重启阈值和正常采样。

PlayerStrike v1/v2 未配置弹反。模拟在挑选本步输入前清除键盘与手柄的弹反边沿，后续攻击或重置可照常消费。v3 保留有效动作之间的采样顺序。[无窗口回放](tests/ParryInput.test.wang)核对了两端输入。

战斗已接收的三次快按各有独立寿命。默认窗口可在第 1、8、15 个世界步进入三招。第二招只保留一个终结技按键。过早排队时，额外按键不会重置现有寿命。原请求过期后，新按键仍可在开窗时触发。停顿、未推进的时缓步和设备暂停不会消耗战斗缓存。失焦清空未交付边沿。掉线清除旧手柄和待交付弹反，保留断开帧的其他键盘输入。恢复首帧不追补暂停时间。

弹反提示按距爆发的世界步计数。领域提前到期时，估算切回正常敌方速度；全局时缓期间，领域持续时间仍按输入步计算。[无窗口回放](tests/ParryInput.test.wang)覆盖这两个边界。

## M4 HD 验收

2026-12-22，macOS Apple M4，OpenGL 1280×720。以下窗口测试使用进程内合成键盘事件、Apple 离线手柄快照或脚本掩码。

```powershell
pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode skill-keys
pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode focus-probe
pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode replay -Counter
```

- 默认和交换绑定各 214 tick。AppKit 与离线手柄每步哈希相同，弹反 1 次、命中 5 次、双方 HP 100 / 36，末值 656576313。第 156 步的两张 PNG 位于 build/actions-pad-default.png、build/actions-pad-swapped.png，CRC32 为 54356471、2385438259。
- 双窗口真实焦点切换和模拟设备断开重连，暂停前与两次恢复后的 CRC32 均为 2176364290。旧 480 tick 回放哈希 28441775，轨迹 1367817846，零掉步。
- 定向严格 VM 与 native 各 58 项通过。覆盖配置、手柄离线快照、采样顺序、快速三按、弹反停顿、切换焦点、重连及旧掩码。实际玩家菜单启动、暂停返回、设置缺失和损坏均通过。
- GameController 枚举 5 次，连接数为 0。采样器逐帧读取已连接设备，尚不能保证捕获完全落在两次采样之间的实体短按。实体手柄、物理延迟、持续 120 Hz 及其他平台未验。
