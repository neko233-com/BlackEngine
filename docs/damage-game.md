# 伤害飘字 · BMFontComp233

在 BlackEngine 根目录执行，目标父目录须已存在，目标项目须不存在：

```powershell
pwsh -NoProfile -File tools/new-damage-game.ps1 -Project ../DamageArena
pwsh -NoProfile -File tools/templates.ps1 -Action Test -Project ../DamageArena
```

想体验 50 种战斗卡，用 `pwsh -NoProfile -File tools/new-damage-game.ps1 -Arcade -Project ../Charm50`。拾取结晶升级，左右移动键点按翻页，1 / 2 / 3 选卡。第 1 页选 1 是闪电链，第 2 页选 1 / 2 是火球 / 火箭筒。工程内 `ARCADE.md` 列出数值和升级规则。此选项需要当前已审阅的 Demo2D 工作树；不带参数仍从锁定的 Git 归档生成。两种工程的状态结构不同，不复用快照。测试入口同样支持 `-Arcade`。

用 Editor 打开新工程，进入 `assets/main.scene`，按 Play。子弹和环绕物命中时，敌人上方会出现伤害值；靠近屏幕顶缘时从敌人下方飘起，避开计时栏。击杀也会显示。默认伤害为 1，显示 45 个模拟 tick（60 Hz 下为 0.75 秒）。暂停时数字停留，重开会清空。

## 调整数字和动效

`assets/damage.prefab` 绑定的是场景节点和项目代码。只有启用组件且所属节点在层级中激活，才会显示伤害。节点控制启用状态，飘字坐标取命中时的世界位置，不跟随节点移动。

| 字段 | 默认 | 含义 |
| --- | --- | --- |
| node / enabled | 1 / true | main.scene 中的节点 ID 和组件开关 |
| script | BMFontComp233 | src 下的 Wang 文件名，不含扩展名 |
| digits | 32 至 41 | 依次对应 0 至 9 的十个图集格号，每格 0 至 255 |
| color | FFD45C | 大写 RRGGBB，无井号 |
| duration | 45 | 1 至 180 个模拟 tick |
| size | 5 | 1 至 24 个世界单位 |
| tween | punch | 动效名，严格小写，见下表 |
| power | 100 | 强度百分比，整数 25 至 200，不写百分号 |

要让数字沿弧线飞出，把文件中的 `"tween":"punch","power":100` 改为 `"tween":"arc","power":125`，保存后重新启动 Play。强度改变位移或缩放幅度，不改变伤害值或持续时间。改动这两个参数会改变绑定和快照布局指纹，不能把旧局的数字池热迁移到新配置。

| tween | 脚本 kind | 效果 |
| --- | --- | --- |
| rise | 0 | 向上飘，逐渐减速 |
| punch | 1 | 命中时放大，回弹后上飘 |
| arc | 2 | 侧向抛出，越过顶点后下落 |
| bounce | 3 | 连续弹跳，高度递减 |
| wave | 4 | 各位数字依次起伏 |
| shake | 5 | 整串短促抖动后平稳上飘 |
| burst | 6 | 散开、聚拢，再向外消散 |

数字与 HUD 共用图集；换主题时保留对应格号。这里只处理位图数字，不读取通用 BMFont 的 .fnt 字体描述。

## BattleNumberHelper

游戏代码传入当前 Session 的 `damageText` 作为显示根。下面的调用互相独立；坐标是命中时的世界位置，不是 UI 像素。换局会重建池并清空分层记录。

```wang
import "BattleNumberHelper.wang" as numbers;
// 参数：根、x、y、样式、数值、分段、单位 UID、是否暴击。
numbers.CreateBattleNum(p.damageText, x, y, 10, 233, 0, uid, true);
numbers.CreateBattleNumText(p.damageText, x, y, 16, "-12", 0, uid, false);
numbers.Heal(p.damageText, x, y, 50);
```

- 1 默认、10 普攻首段使用 Inspector 选中的 tween。11 魔法、12 暴击、13 治疗、14 护盾、16 持续伤害、18 奖励、22 多段有独立表现。明确的暴击标记优先于样式；Demo 不用伤害大小猜测暴击。
- 同一非零 UID 的相邻命中间隔不超过 18 tick（60 Hz 下 0.3 秒）时依次使用 1 至 7 层，之后循环。间隔更长时重置。分段传 0 自动编号，正数指定层序。UID 为 0 时不关联，负 UID 或负分段拒绝。每个 Session 最多记住 96 个单位。
- 普攻取真实扣血前的单位位置和出生 UID，不按怪物数组下标合并。模拟步内生命值净增加时，玩家头上显示绿色治疗。文本入口只接受可选首位 +/- 和十进制 ASCII 数字，超出 int64 或包含富文本时返回 false。正负号用图集 83、84。样式不会修改实际伤害。
- 项目脚本扩展结构化事件时保留独立一行 `// BlackEngine:battle-number/1` 和 `present` 方法。只有旧 hit 接口的自定义组件只能接收普通正值，不能显示带符号的治疗。
- Inspector 预览普通单次命中；运行 `pwsh -NoProfile -File tools/test-damage-game.ps1 -BattleMatrix` 或 `-TweenMatrix` 可在引擎根目录分别读回 Windows 战斗样式或基础轨迹。这里没有移植 Unity 的 Canvas、异步资源视图或整个动画库。

## 旧工程和自定义脚本

旧版 `blackengine.damage-prefab/1` 同时缺少 `tween` 和 `power` 时，继续使用原绑定，不要求新接口、不自动迁移。两项只填一项、名称未知或强度不合法都会拒绝构建。旧脚本不能只加两个配置字段：先用新路径生成参考工程，对照移植组件和同目录的 `src/damage_motion.wang`，再成对添加字段。普通工程和 `-Arcade` 工程都从引擎的 `packages/damage-motion/src/lib.wang` 复制采样器；创建后只依赖项目内的副本。

要换实现，复制 `src/BMFontComp233.wang`，把 `script` 改为新文件名（不含扩展名），保留 `Pool` 类型和 `create`、`hit`、`tick`、`emit` 签名。使用动效时，还须满足以下约定：

- 脚本用 UTF-8，单独一行写 `// BlackEngine:damage-tween/1`，行首行尾不留空格。保留同目录的 `damage_motion.wang`，不要用它作为组件名。即使组件或上级节点停用，也会检查这些依赖。
- 实现 `pub fn configure(p: Pool, kind: int64, power: int64)`。绑定在创建数字池后调用一次，传入上表序号和强度。标记只声明接口，不能保证自定义实现与参考动效一致。

只运行可信项目的代码。直接运行 Wang 测试使用创建时的 `src/damage_binding.wang` 快照；玩家构建在隔离副本中按当前 prefab 生成绑定，不改写项目源码。

## 运行路径

- `src/main.wang` 在扣血前记录位置和伤害，避免从击杀计数推测事件。每个 Session 都有自己的事件缓冲与 96 个可复用槽位，满时覆盖最旧一条。
- `src/gameplay.wang` 每个模拟步推进一次计时，重绘不推进。先画世界，再追加数字，最后画 HUD。
- 组件用整数拆位，直接向原 GPU 精灵批次写入图块、位置、颜色和透明度，不逐帧创建文本对象。世界和数字共用前 880 个实例；装不下的数字整串跳过，给 HUD 留出 144 个实例。

脚手架只从已审阅的 Demo2D 版本新建工程，不给已有项目打补丁，也不改默认模板。在引擎根目录执行 `pwsh -NoProfile -File tools/test-stage-damage-prefab.ps1` 检查旧绑定、七种配置、非法输入和重载指纹。这个测试只检查两种玩家入口暂存的源码，不验证设备渲染。执行 `pwsh -NoProfile -File tools/test-damage-game.ps1` 可另建独立测试工程。

Windows x64 下加 `-WindowsPlayer` 可构建 EXE 和 MSI，不安装。脚本在隐藏窗口运行原生玩家，校验第 232 个 tick 的首杀、飘字上移和淡出。运行目录的 `windows/tick-240.png` 和 `windows/trace.json` 分别记录画面和逐次读回的游戏状态。
