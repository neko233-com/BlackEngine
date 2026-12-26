# Starfall · 对战练习桌

从 BlackEngine 仓根按 [README](README.md#运行) 运行。无参数打开对战，传入 `--collection` 打开收藏页。本轮 macOS M4 本地构建可直接启动。

```powershell
. ./scripts/guard.ps1
Invoke-BeProcess "$PWD/examples/HandCanvas/build/Starfall-0f191e3ba1" @() 600
```

## 试一局

1. 把鼠标移到最左边的白狐。牌抬起并转正，旁边的牌向外让开。蓝色数字是费用，金色是攻击，红色是生命。
2. 按住向上拖到中线下方的青色区域，松手。剩下 7 张手牌、4 点法力。手里原来的 1 号牌离开了，桌上生成 104 号白狐棋子，攻击 2、生命 2。再次出牌时，已有棋子会让出所选的插入位。
3. 从白狐棋子拖向左边的金龙。准星高亮后松开，双方同时受伤，各剩 1 血。白狐变暗，本回合无法再攻击。
4. 按 Enter 或点 END TURN，法力回满，白狐恢复行动。再攻击金龙，两枚棋子一起离场。手牌仍为 7 张。
5. 右键或 Esc 可取消拖动。R 重开。关闭窗口退出。练习对手在交战时反击，没有主动 AI。清空敌方获胜，耗尽所有手牌与己方棋子仍未清场则失败。

## 卡面视差和键盘对战

键盘选中后，鼠标接手时保留抬起的牌，按当前绘制顺序进行命中。接手会撤销键盘选位或攻击预览。M4 HD 窗口内注入四次右移，再在重叠点 (668, 650) 按下，命中可见的第 4 张，底下为第 5 张。战斗摘要为 1030784135。

**键鼠接续**。鼠标抬起一张牌后，左右键从这张牌继续，空格直接预览，再按一次确认。没有选中牌时，第一次空格只选牌。拖动中若窗口丢失指针捕获，或未松手就又收到按下事件，旧手势作废。重新按下即可正常出牌。

鼠标拖牌或瞄准期间，R 保留当前手势。按住 R 松开鼠标后，需先松开 R 再重新按下。键盘预览期间可以直接用 R 重开。[定向无窗口回归](DuelKeys.test.wang)已通过 VM 与 native，实体按键与鼠标联动待验。

2026-12-22 在 M4 原生 HD 用下方的 `DuelKeysProbe` 和 `DuelProbe` 复验。进程内事件悬停第 4 张，分别左选 3、右选 5、预览 4。Esc 后 8 张、5 法力、零棋子，哈希 46971884。另两次拖到合法位置后中断，均未结算。下一次正常拖动只召唤一个棋子。键盘和鼠标的双亡哈希均为 992300144。单独运行 `DuelKeys.test.wang` 严格 VM 与 native 各通过 10 项，胜局哈希 235580609。实体键鼠和系统按键重复仍待验。

悬停后在牌内移动鼠标，可看见近处的粒子和远处的光景朝不同方向移动。按住拖出后，视角随牌在桌面的位置变化。**右键点手牌或选中后按 I** 可放大并转动视角。点击、按 I 或 Esc 返回。拖动时右键仍然取消。特写期间牌桌暂停，关闭点击不会落到回合按钮上。

用 ← → 选牌，空格预览出牌，← → 改落位，再按空格确认。按 ↑ 选己方棋子，← → 切换棋子，空格瞄准，← → 选择敌人，空格攻击。↓ 回到手牌。Esc 取消。Enter 在没有预览时结束回合。金色菱形跟随棋子 UID，刚召唤的卡牌尚未变成棋子时不能攻击。

在手牌与棋子间往返时，各行保留上次选中的牌或棋子。确认、取消或鼠标接手后重新选择。两项[无窗口回归](DuelKeys.test.wang)验证返回原卡、瞄准时选中原棋子，以及鼠标新选中牌可作为下次方向键的起点。来回切换不改变对局哈希。

对战和收藏页空闲时，用主键盘 **1 / 2 / 3 / 4** 分别请求 1280×720、1920×1080、2560×1440、3840×2160 的窗口内容大小。也可直接拖动窗口边缘。不改变系统显示模式，宿主可限制实际尺寸。当前只把 HD 列入日常验收。

### 视觉实现

- [Fan](Fan.wang) 为每张牌保存独立的视角、抬升和单次扫光时钟。抬起和开始拖动各触发 620 毫秒的反射，持续移动不会重置。松手召唤后在收牌阶段再扫一次。棋子出现时切换为独立的椭圆裁切与落地脉冲。
- [四类粒子](src/CardParticles.wang) 分别为余烬、气泡、紫色星晶和金鳞。远近两层随视角反向移动，眼睛与面甲区域留出遮挡。对战牌的画面与眼睑、耳坠等一起平移，手牌矩形与命中轮廓保持原位。全幅特写保留原图边缘，用独立光景、粒子和反射表现深度。
- [卡面反射](src/CardFoil.wang) 采用斜向主光、窄副光和彩箔刻纹。六秒循环独立于主动扫光。金属框接收同向反光，数值宝石最后绘制。牌背和棋子不使用卡面反射。当前四幅原画每幅仍为 625×625，八张牌分相位复用。

### 2026-12-22 M4 原生 HD 复验

Wang release `fb8343f68d1a`，GUI v0.4.0，AppKit / OpenGL 1280×720。最新玩家严格检查 43 模块通过。本地可执行文件 SHA-256 前缀 `5a9710099d`，运行目录为仓根。

| 关闭的图层 | 白狐 | 海潮 | 月蚀 | 金龙 |
| --- | ---: | ---: | ---: | ---: |
| 视差 | 47540 | 47544 | 47537 | 47543 |
| 粒子 | 2738 | 3496 | 4296 | 3086 |
| 彩箔与扫光 | 36622 | 39987 | 44640 | 33125 |

[CardFinishProbe](CardFinishProbe.wang) 固定时刻和几何，表中为逐卡画内 RGB 变化像素。画框外及三个数值区域均为 0。触发起止、六秒回环、棋子与牌背对照均为 0。收藏页八张牌露出区域合计变化 50574 像素，其他区域不变。四幅特写的画外与静止区均无变化。

[DuelKeysProbe](DuelKeysProbe.wang) 通过应用内事件走实际 Poll。白狐特写在相同相位下向左、向右、回到左侧的画内 CRC32 为 2154041912、2769935224、2154041912。复验按 1 请求 HD、窗口失焦、孤立松手、预览期间 Enter、关闭时点中回合按钮、键盘选敌往返与重开。召唤哈希 1368026150，首次攻击 1200862752，双亡 992300144，与鼠标结果一致。原 [DuelProbe](DuelProbe.wang) 鼠标跨侧插入哈希 739064278。新起手与悬停 CRC32 分别为 2277185782 和 1000467457。

VM 与 native 各通过 45 项，分布为 Duel 7、Table 6、Formation 6、Fan 7、Confirm 5、DuelKeys 7、CardMotion 7。完整键盘胜局哈希 235580609。卡面 A/B 和收藏特写此前也在 4K 客户区通过。4K 按键采集曾在截图后失去前台焦点，改为对局结束后编码 PNG，仅在 HD 复验。未验证新版非 HD 切换、实体设备、实际显示间隔及其他平台。

本地留存 `build/hand-canvas/verification/Foil-1010219304/` 中的卡面、悬停与瞄准原生 PNG。下面的命令默认只跑 HD。要单独验证一项，缩短对应列表即可。

## 输入、表现与模拟

- [Fan](Fan.wang)按稳定 ID 为八张牌保留各自位置、倾角、宽度和弹簧速度。反算命中使用与绘制一致的旋转基及圆角。抬牌后保留原命中范围，横移至邻牌时交接。
- [Table](Table.wang)只在合法松手时调用 [Duel](Duel.wang) 的 Play 或 Strike。刚按下时保留抓取偏移，向上拉出后向牌心收敛。过渡动画不改变规则哈希。取消、越界、失焦和重新布局不扣费，拖到回合按钮不会误召唤。
- [Battle](src/Battle.wang)调用原生窗口的悬停和指针捕获。卡牌和棋子共用[动态插画](src/Portrait.wang)，[边框和数值](src/Pieces.wang)分别绘制。出牌后短暂收牌，随后显示独立棋子。棋子有自己的 UID、攻击、生命和行动状态。桌面最多七枚友方棋子。对战不读写收藏存档，也不引用外部模板工作区。

## 抽牌让位与移动命中

将第二张牌向上抽出，其他牌随抽出距离合拢。移动到己方区域时，星形标记指示松手后棋子的中心。越过已有棋子时它会平滑让位，取消后回到原位。松手以最后坐标选择插入位置，预览不会扣费。

[Formation](Formation.wang) 按棋子 UID 保存弹簧、飞行起点和落位时间。连续出牌时两枚棋子各自落位。前 90 毫秒处于收牌阶段，此后按可见椭圆的大小和位置选取。瞄准不会中断正在进行的落位。卡牌、棋子和战斗哈希分别由 Fan、Formation 和 Duel 管理。

收牌期间，点中遮在棋子上面的过渡牌会忽略这次按下。落地后重新点击即可选择新棋子。露在牌上方的棋子仍可瞄准。[定向回归](Formation.test.wang)覆盖两种绘制顺序，以及落地后选中刚召唤棋子的 UID。点击被挡时对局哈希保持不变。

棋子跃起经过回合按钮时，点按钮会照常结束回合。按住按钮拖到敌方后松手会取消这次点击。[无窗口回归](Table.test.wang)用七枚棋子复验了按钮与棋子重叠时的两条操作。

连续攻击时，每枚棋子按自己的 UID 播放 240 毫秒的跃起或受击反馈。第二次攻击开始后，第一次攻击涉及的其他棋子继续完成动作。[无窗口回归](Formation.test.wang)验证两次攻击的受击进度各自结束，最终对局哈希与直接执行规则一致。

整桌绘制还需锁定 GUI 的 `gui.Ui` 窗口上下文。当前离屏缓冲入口可复验独立卡面着色器，整桌生产绘制的 Full HD 像素与实体输入另验。

## 有界复验

在仓根使用已经验证的 GUI 缓存。默认原生 HD，依次检查材质、键盘与[鼠标轨迹](DuelProbe.wang)。新输出只在当前 guard 目录中存在，退出前可查看。

```powershell
. ./scripts/guard.ps1
. ./tools/resolve-gui.ps1
$w=Get-Wang
$demo=(Resolve-Path ./examples/HandCanvas).Path
$prior=$env:WANG_HOME
$lease=New-BeRunCache
try {
    $cache=Join-Path $PWD 'examples/ChronoArena/build/wang-home'
    if (Test-Path "$cache/.verified") { $env:WANG_HOME=$cache }
    [void](Get-BeGuiRoot -Editor $demo)
    foreach ($name in 'Duel','Fan','Table','Formation','Confirm','DuelKeys','CardMotion') {
        $argsTest=@('test',"$demo/$name.test.wang",'--strict','-j','1','-v')
        Invoke-BeProcess $w $argsTest 60
        Invoke-BeProcess $w ($argsTest+'--native') 90
    }
    $dir=$lease.FullName
    [void][IO.Directory]::CreateDirectory("$dir/examples/card-lighting")
    [void][IO.Directory]::CreateDirectory("$dir/build")
    Copy-Item ./examples/card-lighting/starfall.png "$dir/examples/card-lighting"
    foreach ($probe in 'CardFinishProbe','DuelKeysProbe','DuelProbe') {
        $entry="$demo/$probe.wang"
        Invoke-BeProcess $w @('check',$entry,'--ownership') 60
        $built=Invoke-BeBuildBin -Wang $w -Entry $entry -Root $demo -OutDir "$dir/$probe" -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 180
        Push-Location $dir
        try { Invoke-BeProcess $built.Exe.FullName @() 70 } finally { Pop-Location }
    }
} finally {
    $env:WANG_HOME=$prior
    Close-BeRunCache $lease
}
```

## 加入卡面扫光之前的画面对照

2026-12-22 Apple M4 OpenGL，release Wang `fb8343f68d1a`、GUI v0.4.0。玩家 39 模块、探针 44 模块严格检查通过。当时增量只测 Fan、Table、Formation，VM 与 native 分别通过 7、6、6 项。两档原生窗口均复核双亡和重开。

| 原生客户区 | 起手 PNG 的像素 CRC32 | 召唤后 CRC32 | 初始规则哈希 | 双亡后规则哈希 |
| --- | ---: | ---: | ---: | ---: |
| 1280×720 | 24058202 | 4226605651 | 46971884 | 992300144 |
| 3840×2160 | 103146885 | 18220907 | 46971884 | 992300144 |

两档都跑了右键取消、失焦后松手、召唤、瞄准、伤害、回合恢复和重开。重开后从 (152,390) 出牌，100 毫秒时点 (640,390) 不会误选，点 (424,373) 能选中正在落位的 104 号棋子。拖第二张牌时，白狐横坐标从 640 经首步 653 到 708。指针在 380，落位标记在 572。取消后再出牌，松手改到另一侧，两档插入后的规则哈希均为 `739064278`。

本机保留 `build/Formation-171dae69/` 中的 Insert 读回。HD 为整帧，像素 CRC32 为 2837425110。4K 为原生客户区的 1680×960 局部，CRC32 为 1984609734。两档均检查了落位标记的中心像素。输入由进程内注入。未测实体鼠标、触控、120 Hz、整台 4K 显示器和其他系统。
