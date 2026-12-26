# Starfall · 扇形手牌与棋子对战

**右键点牌或按 I 放大，移动鼠标查看视差、粒子与彩箔反光。** 方向键选牌、空格预览，再按空格确认。空闲时数字键 1–4 请求 HD 到 4K 窗口。见[操作和原生读回](Duel.md#卡面视差和键盘对战)。日常复验仅使用 HD。

[原生玩家](src/main.wang)默认进入[对战练习桌](Duel.md)。鼠标横移选牌，向上拖到中线下方，松开召唤。再拖动场上的椭圆棋子瞄准敌人。回合结束时按 Enter 或点 END TURN。右键或 Esc 取消，R 重开。

## 收藏页

启动时加 `--collection` 进入收藏、背包和商店。存档只记录这套收藏规则。

[窗口入口](src/main.wang) 共用一套 Canvas、RectTransform 和[事件系统](EventSystem.wang)。上排有三件商品，中排是四个背包槽，下排是八张叠放的牌。初始有 4 金。点击手牌打出并得到 1 金，点击背包牌补进手牌空位，点击商店牌花 2 金放入背包。拖动可以指定空位，错误目标、余额不足和满槽都不改变物品或金钱。

- 按 **S** 保存一局，按 **L** 恢复。下次启动默认仍发初始牌，R 重发不覆盖存档。见[存档、续玩和手牌缩图对照](Collection.md)。
- 方向键按实际卡牌中心移动焦点，Tab 向前循环，Shift+Tab 向后循环，跳过空槽。Return 和数字键盘 Enter 共用一次确认，按住不重复出牌。Esc 或右键取消，R 重发。关闭窗口退出。
- 槽位 ID 在缩放和转屏后保持不变，物品 ID 随交易移动。指针按下后独占本次操作。重复按下不改变来源，其他指针不能接管。失焦、改变窗口大小或安全区、释放到外部取消本次操作。
- 选中非空槽，按空格或 I 查看动态特写。再按一次、按 Esc 或点击即可返回。查看时方向键、出牌和重发暂停，关闭时的点击不会触发交易。拖动中不能打开，失焦或布局变化时自动关闭。
- 复用 [Starfall 插画](../card-lighting/starfall.png) 的四个区域，与 ChronoArena 共用[前台窗口检测](../input/AppKitFocus.wang)。进程内键盘和[鼠标事件](PointerEvents.wang)注入与 PNG 读回仅用于 [WindowProbe](WindowProbe.wang)、[InspectionProbe](InspectionProbe.wang)、[SaveProbe](SaveProbe.wang)、[ThumbnailProbe](ThumbnailProbe.wang) 和 [DuelProbe](DuelProbe.wang)。这里用独立的收藏规则，不替代独立 CardBattle 的战斗场景。

## 运行

在 BlackEngine 根目录使用本机 Wang 与 pwsh。当前窗口需要 macOS 图形桌面，默认 1920×1080 横屏。GUI 固定在 v0.4.0 的 `d5f037eefcd5cc2ed35bdf85750c167936e8bda3`。若已有 ChronoArena 的已验证缓存，可以按下面的命令仅在本次运行复用。首次缺少依赖时，先在所用的 WANG_HOME 下单独执行 `Invoke-BeProcess $w @('get',$demo) 120` 解析已有锁。

```powershell
. ./scripts/guard.ps1
. ./tools/resolve-gui.ps1
$w = Get-Wang
$demo = (Resolve-Path ./examples/HandCanvas).Path
$prior = $env:WANG_HOME
try {
    $cache = Join-Path $PWD 'examples/ChronoArena/build/wang-home'
    if (Test-Path (Join-Path $cache '.verified')) { $env:WANG_HOME = $cache }
    [void](Get-BeGuiRoot -Editor $demo)
    $entry = 'src/main.wang'
    # 改为 'WindowProbe.wang' 验收交易，或 'InspectionProbe.wang' 验收动态特写。保持窗口在前台。
    $out = Join-Path $PWD 'build/hand-canvas'
    $build = Invoke-BeBuildBin -Wang $w -Root $demo -Entry "$demo/$entry" -OutDir $out -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 180
    $exe = $build.Exe.FullName
    if ($entry -in 'WindowProbe.wang','InspectionProbe.wang') {
        Invoke-BeProcess $exe @() 45
        # 仅 WindowProbe 另支持 Invoke-BeProcess $exe @('--portrait') 45
    } else {
        # 收藏页改用 Invoke-BeProcess $exe @('--collection') 600
        Invoke-BeProcess $exe @() 600
    }
} finally {
    $env:WANG_HOME = $prior
}
```

规则测试不需要打开窗口。

```powershell
. ./scripts/guard.ps1
$w = Get-Wang
foreach ($name in 'Collection','SaveSlot','SaveKeys','PointerLifecycle','EventSystem','Confirm','Viewport','Layout','Inspect','InspectionInput','InspectionLayout') {
    $a = @('test',"examples/HandCanvas/$name.test.wang",'--strict','-j','1')
    Invoke-BeProcess $w $a 90
    Invoke-BeProcess $w ($a + '--native') 90
}
$focus = @('test','examples/HandCanvas/Focus.test.wang','Solved','--strict','-j','1')
Invoke-BeProcess $w $focus 60
Invoke-BeProcess $w ($focus + '--native') 60
```

## 狐与枫叶

对战与收藏共用 [Ember](src/Ember.wang) 特写。前景枫叶落到鼻尖，2.12 到 2.30 秒停留，眼睛跟随、眨眼，呼气吹动四根胡须并带走叶片。后景叶从耳后经过。特写使用独立的六秒显示时钟，原画仍为 625×625。

M4 原生 HD 1280×720，画心边长 472 像素。与同时刻关掉这层的画面对照，1.50 秒后景变化 38 像素、耳内 0，2.12 秒鼻尖 924、眼部 388、脸颊 0，3.04 秒飞叶 811、胡须 234、鼻尖残留 0。牌框外对照变化为 0。特写起点与六秒末 CRC32 均为 3070071389。关闭后牌桌 CRC32 恢复到 1460268158。事件由窗口内注入，未测实体鼠标。

先跑 `Ember.test.wang`、`DuelKeys.test.wang` 的 Handoff、`InspectionInput.test.wang` 的 Reset、收藏及存档 Restore / RecoveryKeeps，再核验玩家与探针入口。已通过后，复用本地锁定 GUI，在仓根仅采集本场景。

```powershell
. ./scripts/guard.ps1
. ./tools/resolve-gui.ps1
$demo=(Resolve-Path ./examples/HandCanvas).Path
[void](Get-BeGuiRoot -Editor $demo)
$probe=Invoke-BeBuildBin -Wang (Get-Wang) -Root $demo -Entry "$demo/InspectionProbe.wang" -OutDir "$PWD/build/hand-canvas" -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 150
Invoke-BeProcess $probe.Exe.FullName @('--ember') 32
```

输出 `build/Ember-HD-Leaf.png` 和 `build/Ember-HD-Gust.png`。本次留样在本机 `examples/HandCanvas/build/Ember-a2481805be/`。

## 金龙特写

在对战中右键点金龙，或在收藏页打开 SOLAR。龙眼跟随锦鲤，鱼潜入浪中时视线回向嘴边。两根龙须从下颌向末端传递摆动，鱼跃时经过龙须前方。吐息分为焰芯、外焰、分叉和飞散的火星。动效由 [Dragon.wang](src/Dragon.wang) 在特写像素上绘制。龙身、鳞甲、远景沿用 625×625 原画，缩略牌与棋子保持原效果。

特写下颌会随吐息开合。局部像素绕固定铰点移动，上颌轮廓和两根龙须的附着点保留，火焰和锦鲤继续绘在前方。[无窗口回归](Dragon.test.wang)验证冷暖开合、观察方向限幅和六秒循环，局部源图采样位移小于 10 个像素。

[DragonProbe](DragonProbe.wang)接受一个新 PNG 路径。在 M4 原生 OpenGL 的 1920×1080 离屏目标，同相机、同时间固定下颌对照，变化的 2,677 个像素均在下颌区，两根龙须的附着点无像素变化。相隔六秒的帧 CRC32 均为 `4115235997`。探针只保存一张开合帧，实时窗口和实体输入待验。

2026-12-22，按下节 `InspectionProbe --solar` 命令在 M4 OpenGL 的 1280×720 窗口回读。Wang release `FB8343F68D1A`，GUI v0.4.0。普通玩家和探针分别通过 44、43 模块所有权检查与原生构建。实际运行探针。对照组只把龙固定在第 3 秒，锦鲤、视差、粒子和扫光使用相同时间。

| HD 特写，画心 472×472 | 结果 |
|---|---|
| 虹膜、龙须、火焰、角部变化像素 | 315、2235、2954、0 |
| 鱼头覆盖处，移除锦鲤和保留锦鲤时的变化像素 | 52、0 |
| 跃起与入水时瞳孔暗区中心相对眼心的水平位置 | 6.0、7.8 像素 |
| 眼区水平差平方和，默认采样与线性采样 | 均为 10680923 |
| 0 秒、3 秒、6 秒整帧 CRC32 | 3218721088、4101039130、3218721088 |
| 牌框外变化、关闭前后牌桌 CRC32 | 0、均为 1460268158 |

读回保存在运行目录 `build/Solar-HD-4.png` 与 `build/Solar-HD-Inhale.png`。本次只测 HD，分层高分辨率原画、全身动画和实体输入仍待验。

## 金鳞入水

在初始牌桌按一次右方向键选中 105 号槽，按空格看 SOLAR。近景的[锦鲤](src/Solar.wang)采用独立绘制的鳞片、鱼鳃、胸鳍和两瓣尾鳍。鱼身沿脊线弯曲，尾鳍跟随尾柄方向。落水时前景浪峰遮住鱼身，水滴沿抛物线落下。遮挡边界按当前画标定。龙和浪的底图仍为 625×625，手牌缩略图保留原有龙眼和火焰动效。

从仓根运行以下定向检查。使用已缓存的 GUI v0.4.0，沿用上方的编译器配置。检查只打开 SOLAR，仍核对八张叠牌的可见部分、整帧循环、关闭手势与下次点击。测试窗口需要前台焦点。

```powershell
. ./scripts/guard.ps1
. ./tools/resolve-gui.ps1
$demo = (Resolve-Path ./examples/HandCanvas).Path
$w = Get-Wang
$prior = $env:WANG_HOME
$run = New-BeRunCache
try {
    $env:WANG_HOME = (Resolve-Path ./examples/ChronoArena/build/wang-home).Path
    [void](Get-BeGuiRoot -Editor $demo)
    $entry = "$demo/InspectionProbe.wang"
    Invoke-BeProcess $w @('check',$entry) 60
    $built = Invoke-BeBuildBin -Wang $w -Entry $entry -Root $demo -OutDir "$($run.FullName)/bin" -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 140
    Invoke-BeProcess $built.Exe.FullName @('--solar') 90
} finally {
    $env:WANG_HOME = $prior
    $run.Lease.Dispose()
    [void](Remove-BeRunCache $run.FullName)
}
```

2026-12-22，Apple M4，原生 OpenGL，Wang release SHA-256 前缀 `FB8343F68D1A`。玩家 29 个模块与探针 35 个模块均通过严格检查和原生编译。实际运行探针。表中局部像素数来自同一时刻、相同采样下开启与关闭相应图层的 RGB 对照。

| 金龙更新前的[回读](InspectionProbe.wang) | 1280×720 | 3840×2160 |
|---|---:|---:|
| 鱼头区 / 尾鳍区，0 秒 | 584 / 783 | 4427 / 5177 |
| 胸鳍区，0.5 秒 / 5.5 秒 | 165 / 21 | 1337 / 195 |
| 眼部区，0.5 秒 / 5.5 秒 | 36 / 36 | 324 / 324 |
| 额外鳞纹，0 秒 | 0 | 2015 |
| 入水区，3 秒，与无鱼底画比较 | 0 | 0 |
| 入水区，3 秒，与不遮挡鱼身的画面比较 | 2601 | 17492 |
| 0 秒和 6 秒整帧 CRC32 | 973011542 | 419287720 |
| 特写打开前和关闭后牌桌 CRC32 | 3764906195 | 833771857 |

两个胸鳍相位的头部位置和角度相同。龙脸、浪面参照区与一秒时的画框均无变化。探针对胸鳍两帧和入水一帧改用局部读回，4K 三次参考图合计从 99,532,800 降至 6,250,000 个 RGBA 字节，前后各区域计数一致。未测进程峰值内存或帧率。输出 `build/Solar-HD-4.png`、`build/Solar-4K-4.png` 和直接按像素读回的 `build/Solar-4K-Detail.png`。未验证实体 4K 屏幕完整显示。

[输入回归](InspectionInput.test.wang) 在左键关闭到抬起之间注入回车、R、空格和导航，修复前新增四项在 VM 与 native 均失败。现在关闭手势独占输入直到抬起，期间继续采样按住的动作键。失焦或重排能结束丢失了抬起事件的手势。连同 Inspect 和 Confirm，VM 与 native 各通过 17 项。两档窗口用进程内 AppKit 事件验证键盘隔离和重复按下，松开后独立点击 108 号槽只出牌一次，余额为 5。实体键鼠和触摸仍待验。

## 月蛾与日蚀

启动后按空格打开第 104 槽的 ECLIPSE。2026-12-22 在 Apple M4 上使用 Wang release `D3AC8EA0178B` 和锁定的 GUI v0.4.0。普通玩家和 InspectionProbe 分别通过 28 和 34 模块的所有权检查与原生编译，实际运行探针。

[月蛾](src/Eclipse.wang) 在前景独立绘制，四翼绕胸部转动，后翼延迟跟随。按透视求每个像素在翼面上的位置，绘制翅脉、眼斑和珐琅鳞纹。后景轨道在头盔处截断。新图层按窗口像素生成，仅在特写显示，主体骑士仍来自 625×625 原画。

移动观察方向时，前景月蛾在原有飞行轨迹上平移并倾斜。靠近左侧画框时横向位移逐渐减小，翅膀和微光留在原画范围内。[无窗口回归](Eclipse.test.wang)验证居中时的原轨迹、视角极限、181 个相位和六秒循环。

[月蛾离屏探针](EclipseProbe.wang)在 M4 以 1920×1080 绘制正式特写片元着色器。固定时刻和视角，只把月蛾姿态设为居中作对照。以两种姿态的中心为圆心，原画半径 25 的并集内有 3104 个变化像素，半径 125 的并集内其余区域有 37120 个，范围外为 0。正常帧第 0、6 秒的 RGBA CRC32 都是 `3260776790`，居中对照为 `2162184038`。运行探针时传入新 PNG 路径及 `--moth`。完整对战画面与实体输入待验。

特写中，骑士的内层镜头会随视角横移，面甲的光阑独立起伏。固定外框遮住光源边缘。缩略牌沿用原本的闪光。两项[无窗口回归](Eclipse.test.wang)在 VM 和 native 均通过，覆盖 181 个相位、三个视角、六秒接缝及镜头可见范围。

[面甲探针](EclipseProbe.wang)在 M4 的 1920×1080 离屏缓冲中，以同一时刻、相机和插画比较居中镜头与偏移镜头。旋转后面甲内有 486 个变化像素，面甲外为 0。第 0 和第 6 秒的 RGBA CRC32 均为 `2162184038`。复验时把上面的构建入口换为 `EclipseProbe.wang`，运行时传入一个尚不存在的 PNG 路径。未测实际窗口和实体操作。

| 原生窗口 | 特写边长 | 轨道区变化 | 面甲 / 喙部变化 | 合翼 / 展翼高对比像素 | 鳞纹差异像素 | 首帧与 6 秒 CRC32 |
|---|---:|---:|---:|---:|---:|---:|
| 1280×720 | 472 | 634 | 0 / 0 | 1531 / 3514 | 0 | 1039349966 |
| 3840×2160 | 1250 | 3322 | 0 / 0 | 11031 / 26355 | 34801 | 2779735825 |

轨道与头盔对照同一时刻关闭图层的画面。合翼与展翼分别取 0.3、0.9 秒固定区域，统计相对同刻底图 RGB 绝对差之和超过 210 的像素，排除柔光。投影行距不足 2.5 像素时关闭鳞纹。单独开关鳞纹，两档面甲均零变化。初版光晕误改 HD 静止区 190 像素，缩小渐隐范围后两档均为零。探针写出 `build/Inspect-Moth-300000.png`、`build/Inspect-Moth-900000.png`，4K 前缀为 `Inspect4K-`。

[关闭手势](InspectionInput.test.wang) 修复前重复左键按下穿透到底牌，VM、native 与原生 HD 窗口均复现。现在关闭特写后忽略同一手势的重复按下，到释放、失焦或重新布局时解除。右键关闭不阻断下一次左键。InspectionInput、Inspect、Confirm 在 VM 与 native 各通过 13 项。HD 与 4K 原生窗口用进程内 AppKit 事件先验证牌桌恢复，再独立点击同一位置的第 108 槽，只打出 1 张，余额变为 5。实体设备仍待验证。

## TIDE 耳坠视差

对战中右键放大 TIDE，左右移动指针。耳钉固定在耳垂，珍珠和下方的海蓝宝石按[两节链条](src/Tide.wang)摆动。宝石位移更大，珠面高光和落在衣领上的软影随观察方向改变。收藏页保持正视角的周期摆动，缩略牌和棋子沿用原效果。

TIDE 特写中，船长的虹膜和瞳孔随刻度盘转动并响应视角。眼角固定，前层眼睑闭合时遮住瞳孔与光点。耳饰和后景各沿用原有动作。[无窗口回归](Tide.test.wang)验证视角极限、全闭与半闭眼睑、眼眶边界和六秒循环。

[TideProbe](TideProbe.wang) 的 `--gaze <新 PNG 路径>` 在 M4 原生 OpenGL 的 1920×1080 离屏目标实测。开眼时仅改变观察方向参数，86 个像素变化全部位于眼区。闭眼两组的 CRC32 同为 `672652740`，起点与六秒末同为 `984695068`。探针只保存一张开眼图。前台窗口和实体指针待验。

[离屏探针](TideProbe.wang) 复用特写片元着色器和观察参数，在同一帧只将两节链条和投影偏移固定到正视角作对照。Apple M4 原生 OpenGL 离屏目标 1280×720、画心 472×472。左右视角下珍珠区域分别变化 645、621 像素，宝石区域变化 332、325 像素，耳坠范围外均为 0。右视角起点和六秒末 CRC32 同为 3414788393。Wang Release `889B115949EF`，两项运动测试 VM 和 native 均通过。探针只绘制卡面与边框，未绘制牌名，未测前台窗口和实体指针。

在仓根复用上文的锁定 GUI 缓存。探针只允许 macOS 无窗口上下文，输出 `build/Tide-HD-900.png`。

```powershell
. ./scripts/guard.ps1
. ./tools/resolve-gui.ps1
$demo=(Resolve-Path ./examples/HandCanvas).Path
[void](Get-BeGuiRoot -Editor $demo)
$w=Get-Wang
$a=@('test',"$demo/Tide.test.wang",'--strict','-j','1')
Invoke-BeProcess $w $a 60 -SlotWaitSeconds 30 -TestQueue @(@{argv=($a+'--native')})
$probe=Invoke-BeBuildBin -Wang $w -Root $demo -Entry "$demo/TideProbe.wang" -OutDir "$PWD/build/hand-canvas" -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 140 -SlotWaitSeconds 30 -RequireOwnership
Invoke-BeProcess $probe.Exe.FullName @() 32 -SlotWaitSeconds 30
```

## 动态特写

以下为加入视差和扫光前的画面对照。当前验证数据见[对战记录](Duel.md#卡面视差和键盘对战)。

手牌区的八张牌直接复用特写着色器，按物品 ID 错开相位。每张牌在原堆叠位置提交，后画的牌面仍遮住前一张。桌面显示时钟在失焦或打开特写时暂停。商店、背包和左侧预览保持静止。InspectionProbe 对照 0 秒和 1 秒，检查每张手牌露出的区域都有变化。HD 合计 20298 像素，4K 合计 186883 像素，其余区域变化为零。六秒时返回牌桌，整帧 CRC 与首帧相同。

[特写绘制](src/Portrait.wang) 按物品 ID 选图，八张手牌共用四幅插画。眨眼、耳坠摆动、面甲光和前后景光效按六秒循环，时间只用于显示。底图采样坐标固定，牌框和[字形](src/Inscription.wang)单独绘制。插画源图每幅 625×625，HD 和 4K 窗口分别显示 472×472 和 1250×1250。放大时使用 Catmull–Rom 插值，所有采样限制在当前图块，结果限制在最近四个原像素的逐通道范围内。尚无高分辨率分层原画或全身骨骼动画。

TIDE 的航海刻度盘在帽子和卷发后转动。前景宝石通过第二个关节跟随耳坠。加入耳坠视差前，固定时间和同一材质下单独关闭新增图层，HD / 4K 的盘面采样区分别相差 1113 / 7979 像素，坠饰区相差 103 / 695 像素，帽子和脸部参照区均无差异。遮挡轮廓为这张图手工标定，换图时需要重标。

另将相同时间的特写与线性采样对照。在每个主体的 104×70 原图单位局部区域，累加水平方向相邻像素的 RGB 差值平方。HD 四处与原线性路径完全相同。4K 实测如下。该指标反映局部边缘对比，不能证明原画细节增加。未测帧率和持续功耗。

| 4K 局部 | 线性 | 限幅后 |
|---|---:|---:|
| EMBER | 8164909 | 11397199 |
| TIDE | 4140572 | 5800256 |
| ECLIPSE | 9910283 | 15412094 |
| SOLAR | 12473260 | 18187359 |

[输入规则](Inspect.test.wang)和[安全区布局](InspectionLayout.test.wang)在 VM 与 native 各通过 4+4 项。M4 的 InspectionProbe 用空格逐一打开 104–107 号槽，尝试确认、重发和移动，分别用 Esc 或点击关闭。首帧保存在 `build/Inspect-1.png` 至 `Inspect-4.png`，4K 前缀为 `Inspect4K-`。下表按 HD / 4K 列出相对首帧的像素变化。

| 图案 | 1 秒时画内 RGB 变化像素 | 2.291831 秒时主体 16×16 区域内 RGB 绝对差之和大于 24 的像素 |
| --- | ---: | ---: |
| EMBER 眼睑 | 67242 / 460205 | 221 / 255 |
| TIDE 耳坠 | 68158 / 475244 | 234 / 176 |
| ECLIPSE 面甲与月蛾 | 81623 / 573426 | 214 / 141 |
| SOLAR 龙眼与锦鲤 | 69174 / 478647 | 255 / 256 |

四幅图在 1 秒时画外和画内静止参照区的变化像素均为零。6 秒时主体采样区逐像素回到首帧。回到 104 号槽后，整张牌桌 CRC 与打开前一致。

## 像素与输入验收

指针按下时以最后绘制的槽位为准。原实现用浮点矩形命中，绘制时分别截断坐标和尺寸。1280×720 零内距时，105 号牌的左缘在 611.2，屏幕上第 611 列已经属于它，按下却选中了 104。末牌右边第一列阴影也曾被算入牌面。[事件系统](EventSystem.wang) 现在每次布局后缓存整像素矩形，绘制和命中共同使用，方向键保留浮点中心。

- 拖动 104 号手牌时，再次在商店 302 按下并松开到空背包槽 204，曾把手牌操作改绑为购买。现在同指重复按下和其他指针介入都不能改变交易来源。首个手势结束后仍可正常购买。[交易测试](EventSystem.test.wang) 修复前 VM 与 native 各 6/7，修复后各 7/7。
- [指针边界](PointerLifecycle.test.wang) 4 项、交易 7 项、[确认键](Confirm.test.wang) 5 项、[安全区](Viewport.test.wang) 5 项和[布局](Layout.test.wang) 4 项，VM 与 native 各通过 25 项。覆盖 HD、4K 坐标，最小 340×450 面板、450 至 733 连续 284 个高度及宽屏切换点。
- [RtAnchored](../../src/ui/Canvas.wang) 现在各自保存四份坐标值。同一 Vec2 可供多个锚点使用。构造之后修改源向量不会联动，动态布局应直接修改 RectTransform 的对应字段。UiCanvas 的独立向量回归双端先失败，修复后各 5/5，CanvasSystem 的 AnchorOffsetAndScaleSolve 也通过。
- [焦点导航](Focus.test.wang) 的两个 Solved 用例在 VM 与 native 均通过，覆盖改变宽高比、调整安全区和存在空槽时的导航。连同上面的 25 项手牌用例和 6 项 Canvas 用例，共 33 项。另在 ChronoArena 跑了 6 项手柄回放和本进程 11 键窗口探针，见[输入记录](../ChronoArena/Ownership.md)。
- [窗口](src/Window.wang) 的 `PollSafe` 接收左、上、右、下四个像素内距。普通桌面入口内距均为零。探针在拖拽中将内距改为 21、42、12、20，验证捕获释放、迟到的抬起不扣款、再次拖入 204 号槽购买成功、数字键盘确认将同一物品放进 105 号手牌。随后在捕获期间打开第二个原生窗口，焦点回到主窗口后再抬起，物品与 3 金余额不变。
- [原生探针](WindowProbe.wang) 还检查了焦点金边首列与前一列、外部安全区内的每个背景像素。窄屏顶栏分开显示金币、选中牌名与交易结果。宽屏限制焦点标签背景宽度，旧版横屏 CRC 不再作为当前基线。

| Apple M4 原生窗口 | 初始与重发 CRC32 | 出牌 CRC32 | 购买补牌与焦点恢复 CRC32 |
| --- | ---: | ---: | ---: |
| 1280×720 | 3764906195 | 3240512441 | 316485286 |
| 3840×2160 | 833771857 | 1981760825 | 696496405 |
| 405×720（前次记录） | 1185349934 | 1612565270 | 3163405126 |

HD 和 4K 各回读五张 PNG，核对 PNG 头的宽高。初始与重发、购买补牌与焦点恢复两组分别 SHA-256 相同，出牌帧与初始帧不同。探针同时检查无安全区时四个角的面板颜色。HD 使用 `build/HandCanvas` 前缀，4K 使用 `build/HandCanvas4K` 前缀，各有初始帧、Played、Reset、Safe、SafeRefocus。重跑会覆盖同名文件。

本地证据在 `build/hand-canvas/verification/`，不纳入 Git。带 Live 的两张是本次初始帧，其他是历史对照。新特写见仓根 `build/Inspect-2.png` 和 `build/Inspect4K-2.png`。

| 文件 | SHA-256 |
| --- | --- |
| HandCanvas-Live.png | `389AB942818A81FEEB62705CFDAEB69CFABB853E92DB6F24CBFF220C24BDA4FC` |
| HandCanvas4K-Live.png | `768D799AF1D6EB3DBB1E313045C90641EBE56FAE7B8EED5C6B328C46146733FC` |
| HandCanvas.png | `A7B3C258C2A97664D51E81B8169B966249C05903C9EBE3FF65F80A3235CBF558` |
| HandCanvas4K.png | `720D0CEEB8C4BB9E49D38952717F4ED30F806D2EF95940187DE276EFCC83FDBB` |
| Inspect-1.png | `30F539110EFEE3F3E04DD0516A41842A112F41E9D126495978FF00FC0084BEDD` |
| Inspect-2.png | `46FBB580F3842A1E41A95C47D02F46DF8390DE03CE46AFC7D29BCF9414EEC61D` |
| Inspect4K-2.png | `648ECA0766F64EB5008EAE78AB94292146CDB7ED578ED77AD16C34EFB60C15CA` |

`--4k` 仅用于两个探针。此次 WindowProbe 的 AppKit 初始客户区为 1920×953。探针为自己的测试窗口设置最小内容尺寸后，宿主实际报告 3840×2160。任何尺寸不符都会报错退出。超出桌面的部分由 OpenGL 回读验证，未调整显示器设置，未验证实体 4K 显示器上的完整可见性。

本轮从 Desktop 下的标准仓根运行 InspectionProbe。WindowProbe 在受管临时目录使用相同素材副本，以免覆盖旧图。默认玩家和探针均已原生编译。实际运行的是探针，使用本进程 AppKit 合成事件与真实前台窗口切换。实体鼠标、键盘、触控硬件、设备自动安全区及其他平台未验证。

加入月蛾之前使用 [ChronoArena 同一 release 编译器](../ChronoArena/Ownership.md) 和 GUI v0.4.0。当时 src/main.wang、WindowProbe.wang、InspectionProbe.wang 分别为 27、33、33 个模块，均返回 `ownership: ok`。后续特写实测见[月蛾与日蚀](#月蛾与日蚀)和[金鳞入水](#金鳞入水)。
