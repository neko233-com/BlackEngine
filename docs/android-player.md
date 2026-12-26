# Android Player（历史原生 GLES 实现）

> `tools/player.ps1 android` 当前使用离线 WebView APK 路径，见 [Android WebView Player](android-webview-player.md)。下文记录之前的原生 GLES/JNI 打包器和 MuMu 验收；其中旧命令、签名和 AAB 信息不描述当前统一入口。

支持 BlackEngine 参考场景和实现游戏 ABI 的 Wang 工程打包为原生 APK 或 [Android App Bundle](android-app-bundle.md)，不是任意 Android 项目的通用导出器。入口 `src/PlayerGeometry.wang` 提供 `player_geometry()`、`player_yaw(ms)` 和 `player_step(...)`。Wang AOT 负责基础几何生成、动画角度和行为状态转换，含 GLB 的场景在构建时预烘焙为 BE2；Android 宿主负责生命周期、输入、AudioTrack 播放、GLES 3.0 呈现和资源更新。3D 普通帧只更新 uniform，创建 GL 上下文或切换场景时上传顶点缓冲；2D 每帧上传项目给出的精灵实例。无 WebView、HTML、Wasm 或 JS 依赖。未使用 Unity Player 或 Unity 运行库。

## 本机构建与验证

Windows x64、pwsh 7.5+、Wang CLI、JDK 17+、Android SDK Platform 35+、Build Tools 35+、NDK r27+。可设置 `WANG_EXE`，或在相邻 Wang 仓库构建 CLI；底层打包器 `tools/pack-apk.wang.ps1` 可显式传 `-Sdk`、`-Ndk`、`-Jdk`。也支持 Android SDK 环境变量及自动发现 Unity Hub 携带的 Google 工具链（本机实测 SDK 36、Build Tools 36.0.0、NDK r27c、OpenJDK 17）。MuMu 必须启用本机 ADB；命令不会选择其他已连接手机。

```powershell
pwsh -NoProfile -File ./tools/player.ps1 android -Graph assets/models.graph.json -VerifyInstall
pwsh -NoProfile -File ./tools/android/verify-mumu.ps1 -Instance 0
pwsh -NoProfile -File ./tools/android/verify-update.ps1
pwsh -NoProfile -File ./tools/android/verify-mumu-update.ps1 -Instance 0
pwsh -NoProfile -File ./tools/android/verify-mumu-bundle.ps1 -Instance 0
pwsh -NoProfile -File ./tools/android/verify-mumu-graph.ps1 -Instance 0
pwsh -NoProfile -File ./tools/android/verify-mumu-layers.ps1 -Instance 0
pwsh -NoProfile -File ./tools/android/verify-mumu-behavior.ps1 -Instance 0
pwsh -NoProfile -File ./tools/android/verify-mumu-static.ps1 -Instance 0
pwsh -NoProfile -File ./tools/android/tests/base-scene.ps1
pwsh -NoProfile -File ./tools/android/verify-mumu-models.ps1 -Instance 0
```

- 第一条从项目资源图的 main 包选取场景、颜色、纹理、音效并编译进 APK 并在默认 MuMu 实例安装验证；去掉 `-VerifyInstall` 则只打包。生成 `dist/blackengine-game.apk`，默认包名 `com.neko233.blackengine.game`。默认 minSdk 26、targetSdk 35，支持 arm64-v8a 和 x86_64。Wang 的临时输出经 NDK 编译为各 ABI 的 `libblackengine.so`，Java 编译为 DEX。签名前 16 KiB 对齐，签名后复验对齐和签名。缺工具或 AOT 失败会报错，不回退。
- 默认签名仅限开发验证，由 Windows DPAPI 保护本用户开发证书。发布时必须另传 `-Keystore` 与 `-KeyAlias`，只在本地终端使用签名工具的交互提示；不同签名不能覆盖安装同包名应用。底层打包器另可用 `-Package`、`-Label`、`-VersionCode`、`-VersionName`、`-Name`、`-OutDir` 定制。正式签名未验证。
- 第二条为单独复验已有 APK，可用 `-Manager` 指定 MuMuManager.exe、`-Adb` 指定 adb.exe。脚本检查 ELF64 双 ABI、拒绝 Web 负载、执行覆盖安装、回查设备端 base.apk 的 SHA-256 和冷启动；仅在目标 Activity 位于前台时截屏。GPU 读回只在 `beProbe` 验证启动时进行两次，普通运行不读回。默认要求第 0 帧和第 24 帧读回的散列不同；已知静态场景可显式传 `-AllowStatic`。统一入口在没有旋转节点或行为表初始状态速度为零时自动传入。两种模式均要求进程存活、原生 GLES 绘制、两个读回、120 帧提交统计和前台截图中存在不同于清屏色的像素，不依赖固定调色板。结果在 `build/android-validation/report.json`、`mumu.png`。
- 第三条通过 JDK 运行 Android 使用的验签类和分块存储器。当前 13543 个反例分为：独立通道 67 个、BE4 分块存储 42 个、BPK2/BPK3/BPK4 图目录和字段 209 个、材质/图集/角色 12778 个、行为表和首包场景 423 个、BEP1 签名与隔离 24 个。还读取发布器产出的 main、quiet、night 和项目粒子目录，验证提交中断、缓存修复、离线验签及恢复烘焙值。这是 JVM 验证，不是设备运行次数。构建时纹理和音频导入需要 Node，Player 不依赖 Node。使用 `JAVA_HOME` 或指定 `-Jdk`。
- 第四至八条分别用一次性 P-256 密钥在 MuMu 上验证四个独立通道、BE4 固定目录、BPK2 资源图、材质层切换和行为表更新。单独的 `-DevelopmentFeed` 编译选项强制开发签名、独立 `.dev` 包名、不授予联网权限；仅从应用自己的外部文件目录读取测试数据。普通构建不包含此读取分支。测试完卸载临时包，不处理已安装的普通包。
- 第九条通过统一入口编译单对象静态场景，使用随机独立包名和开发签名。先用静态选项验证画面，再断言默认动态探针拒绝相同的两帧；结束时卸载测试包。
- 第十条验证底层打包前置检查，27 个错误输入均不得覆盖已有产物。第十一条通过隔离开发包验证真实模型、只换顶点的签名更新、整包替换、坏包拒绝与离线恢复。

## MuMu 帧间隔与内存

先启动已启用本机 ADB 的 MuMu。默认使用 `build/garden-v2` 与 `build/islands`，可传 `-SpritesProject` / `-WorldProject` 指向对应原版工程。默认使用相邻仓的 release CLI，显式 `WANG_EXE` 可对比另一编译器；两者都沿用 APK 的 NDK C++17 `-Os -DNDEBUG`。不改变模拟器分辨率、刷新率或系统音量。

```powershell
pwsh -NoProfile -File ./tools/android/measure-mumu.ps1
pwsh -NoProfile -File ./tools/android/measure-mumu.ps1 -Template demo3d -Frames 7200
```

- 仅测试打包允许 `-MeasureFrames`（1000–216000），仅限 `build/android-frames/<随机 ID>/demo2d` 或 `demo3d`，禁用联网、更新源和发行证书。测试活动在临时 Java 编译目录继承实际 Player，用同一渲染循环、Wang AOT 和触控输入锁存。普通 APK 不编入该活动或帧采样入口。每个应用使用全新随机包名，安装前拒绝已有包，回读 APK 哈希，完成后只卸载自己的探针包；不替换用户应用，不写 dist。
- 模拟每 45 步切换右、下、左、上，3D 同时尝试拾取及转动镜头；每约 360 步重开一次，2D 遇升级或结束即重开。保持真实 60 Hz 时间累加器和每帧最多 8 步，不以固定跑一帧模拟代替真实负载。移动、输入、重置、3D 拾取和非终局比例都有断言。预热 120 帧内第 0、24 帧进行两次 256² GPU 读回并比对；实测区间不额外读回或插入 GPU 栅栏。失焦暂停、尺寸变化、GL 错误或进程重启均作失败。
- 每个目录的 `report.json` 为 `be.frame/1`，另保留设备日志、设备写出的原始报告文本和结束后的前台截图。连续 N 个 `samplesMs` 为 `System.nanoTime()` 记录的相邻 GLSurfaceView 渲染回调起点间隔，含交换、调度及模拟器节奏，**不是实际显示帧率或 GPU 执行耗时**。同帧 `cpuMs` 为原始 onDrawFrame 调用的 GL 线程 CPU 时间，不含交换与采样。预热后首帧、中点、结束各读一次进程 PSS（Debug.getPss 转字节），前两次耗时计入间隔，不计入 CPU 样本。这三点不足以证明无泄漏。
- 本机观测目标：接近 60 Hz 时回调间隔 P95 ≤ 20 ms，另报 >33.33 ms 长帧数和 PSS 变化。脚本只检查数据质量，性能门禁交给统一分析器。与其他平台并行运行可能引入竞争；同配置单轮结果不能单独证明优化收益，不代表 Arm64 或长稳认证。

2026-12-12，MuMu Android 15 x86_64、实际 drawable 2560×1440，GLES 3.2 报告 Adreno (TM) 640（模拟器标识，不代表实体设备）。每次 1800 个连续样本，以下单位均为 ms，取最近秩百分位；PSS 为起、中、末三个值，单位 MiB。

| CLI / 工程 | 间隔 P50 / P95 / P99 | >33⅓ ms | GL 线程 CPU P95 | PSS | 移动帧 |
|---|---|---:|---:|---|---:|
| 基线 2D | 16.666 / 16.964 / 18.609 | 2 | 0.499 | 20.57 / 21.12 / 20.73 | 1794 |
| 候选 2D | 16.668 / 17.086 / 18.712 | 1 | 0.654 | 20.47 / 21.03 / 20.63 | 1795 |
| 基线 3D | 16.662 / 17.975 / 26.788 | 16 | 0.178 | 32.06 / 32.51 / 26.59 | 1734 |
| 候选 3D | 16.667 / 16.896 / 17.964 | 1 | 0.109 | 32.05 / 32.45 / 26.55 | 1743 |

普通构建对照 APK 未安装；脚本生成后的 DEX 检查可见 PlayerActivity，但无 FrameActivity、采样字段或报告文件名（`build/android-frames/53dd90e6fa4b494cbb1e0007788980bf/control/probe-check.txt`）。

四轮均重开五次，3D 两轮都成功拾取五次。2D 和 3D 回调间隔 P95 均在 20 ms 内，但候选 2D 的间隔和 CPU P95 均高于基线，不能说两游戏全面提速。按实际时钟运行，两轮的总步数可能不同。各模板预热的两次读回在基线和候选间分别一致。证据：`build/android-frames/` 下基线 `ce9ad86ddadb480f8bd08fc77abd278b` 与候选 `65886942334c4bc6baae424b7f6280d9` 的 `demo2d/report.json`、`demo2d/garden.png`、`demo3d/report.json`、`demo3d/islands.png` 和各自的 `device.log`。候选 CLI 为同级 Wang 仓 `build/frame-candidate/wang.exe`，具体编译器和安装包 SHA-256 已写入对应报告。

## 工程安装与升级

新工程自带 `player.settings.json`，保存 `applicationId`、`version` 和整数 `build`。旧工程缺少此文件时，先运行一次 `pwsh -NoProfile -File ./tools/player-identity.ps1 -Project <工程路径> -Initialize`；可附 `-ApplicationId com.example.game` 指定唯一 ID。后续移动目录或改标题不要重新初始化。`-Project` 不接受缺失或非法身份，也不按名称或路径推断包名。

- Android 的 package、versionName、versionCode 分别取上述三项。标题取 `game.settings.json` 的 title，按 Android 字符串和 XML 两层转义后写入独立资源。别把相同包名用于两款游戏。升级保留 ID 和签名，递增 build 并设置对应版本名；Android 不根据标题判断应用身份。
- 默认产物 `dist/projects/<applicationId>/android/blackengine-game.apk`，可用 `-OutDir` 改产物目录。`-VerifyInstall` 比对签名包内的身份记录、设备 APK 哈希、PackageManager 回读的 ID / 版本 / 标题；截图和报告写入 `build/android-projects/<applicationId>/`。不传 `-Project` 的引擎场景示例仍保留原路径。
- 每个包在 Android 私有 `no_backup` 目录持有更新缓存。新项目缓存写到其中的 `BEP1/` 子目录；仅 `beProbe` 验证启动会在其父目录写入包名和首次验证时的 build；后续检查读取原值，不依赖硬件 ID、root 或系统级目录读取。`report.json` 的 `identity.restored` 表示这个探针文件已存在，不等于安装包自带已下载的热更。带签名的实际资源恢复由独立热更测试覆盖。
- 复验已经安装的包不必再次安装，例如 `pwsh -NoProfile -File ./tools/android/verify-mumu.ps1 -Game -Sprites -Package com.neko233.samples.garden -Installed`。3D 省略 `-Sprites`。该命令会冷启测试包，使用非默认输出时明确传 `-Apk`。

参考双安装测试：在新工作区及没有安装过这两个样本的默认 MuMu 中运行。脚本不会卸载、清数据或允许降级。

```powershell
pwsh -NoProfile -File ./tools/templates.ps1 -Action Create -Id demo2d -ScenePreset gameplay -ApplicationId com.neko233.samples.garden -Project "$PWD/build/garden"
pwsh -NoProfile -File ./tools/templates.ps1 -Action Create -Id demo3d -ScenePreset gameplay -ApplicationId com.neko233.samples.islands -Project "$PWD/build/islands"
pwsh -NoProfile -File ./tools/android/verify-mumu-identity.ps1
# 已升级的设备和工作区只做原地复核，不覆盖安装：
pwsh -NoProfile -File ./tools/android/verify-mumu-identity.ps1 -VerifyExisting
```

首次测试先装两个 1.0.0 (1) 包。garden 初版存 `build/android-identity/garden-1/`，其后只改工程私有副本中的 version 和 build，生成并安装 1.0.1 (2)。脚本核对两个 UID 与目录、原始探针文件、未修改应用的 APK 哈希，再分别不重装冷启动并实际绘制。

## 2D 游戏工程

```powershell
# 已有工程跳过第一条
pwsh -NoProfile -File ./tools/templates.ps1 -Action Create -Id demo2d -ScenePreset gameplay -Project "$PWD/build/game2d"
pwsh -NoProfile -File ./tools/player.ps1 android -Project build/game2d -VerifyInstall
# 实测模板原始数值、触摸、升级与签名图集；会等待自然升级
pwsh -NoProfile -File ./tools/android/verify-mumu-sprites.ps1 -Project build/game2d
```

不同游戏使用各自的应用 ID，普通验证按应用分目录。热更测试使用无网络权限的一次性独立开发包和 `build/android-bep1-sprites/`。测试进程内音频增益为 0，不改系统音量。发行签名、Arm64 真机仍需另验。

拖动移动；升级时点按左、中、右三栏，右上重开。键盘 WASD 或方向键、数字 1/2/3、R。拾取、计分、升级与界面由项目 Wang 处理。Android 只送按钮位和步数，短按保留到下一步；暂停时清除按键并停步。所有可见 HUD 也在同一批次内，没有叠加 3D 控件。

`-Game -Sprites` 必须与 Wang AOT 入口匹配。JNI 每帧把实际 drawable 尺寸传给 `BEGameSprites`，复用 32 KiB 直接缓冲区。合法批次为 1–1024 个实例，每个 32 字节：归一化中心和尺寸、图块号、RGB24、不透明度、顺时针弧度。负宽度翻转采样而非几何，旋转在像素空间进行。非法批次报错，不绘制部分数据。GLES 3 以一次 `glDrawArraysInstanced` 按提交顺序绘制六顶点四边形，使用非预乘 Alpha 混合，关闭深度和剔除。无软件帧缓冲放大。BE2 只作资源图配套数据校验，不上传或绘制三维物体。

图集必须为 512×512 单层 BTX1，16×16 格、每格 32×32 像素，左上为原点。`texelFetch` 将坐标夹在单格内，避免边缘串色。首包、独立 BE3 和整代 BE4 在线及离线载入均检查尺寸和格式。BE4 切换仅更换资源，保留同一局 Wang 会话；进程重启恢复已提交资源，但不会继续上一局。需要整代更新时使用 `-Bundle -UpdateUrl <HTTP(S) 根地址> -PublicKey <SPKI 公钥>`，不要用 `-Graph` 代替 `-Project` 编译工程。

## 3D 游戏工程

```powershell
# 首次创建；目标必须是新目录。已有工程跳过此行。
pwsh -NoProfile -File ./tools/templates.ps1 -Action Create -Id demo3d -ScenePreset gameplay -Project "$PWD/build/game3d"
pwsh -NoProfile -File ./tools/player.ps1 android -Project build/game3d -VerifyInstall
# 以下独立开发包验证只适用于未修改的参考工程，不覆盖交付 APK 或其报告。
pwsh -NoProfile -File ./tools/android/verify-mumu-game.ps1 -Project build/game3d
pwsh -NoProfile -File ./tools/android/verify-mumu-game.ps1 -Project build/game3d -AuthorPortrait
```

左半屏从任意点拖动移动，右半屏点按拾取，右下两箭头转动镜头，右上重置。支持同时操作摇杆和右侧按钮。外接键盘可用 WASD / 方向键、空格、Q/E、R。左上显示已收集数与总数。验证启动和开发包内音轨增益为零，不影响系统音量。

仅对可信项目使用 `-Project`：项目中的 `src/gameplay.wang` 与引擎一起编译为本机代码。每个 Activity 在 Wang 全局初始化后建立一个游戏实例，GL 线程以 60 Hz 累积步进，每次上限 8 步，未到下一步时保留短按。失焦清输入，后台暂停、恢复不补进后台时间。EGL 重建、签名 BE2 / BE4 切换均不重建该实例；退出 Activity 后释放实例，冷启动不是读档。热更替换资源，不替换项目逻辑。

单帧通过 JNI 复用 68 个浮点数；一次 `glUniform4fv` 上传 17 个四维向量，不逐帧上传模型。第 0 项为相机偏航、分数、拾取提示和目标数，后 16 项为世界偏移与偏航；偏航 100 对应隐藏。角色绕局部中心转动，叠加位移，然后整体转动视角；光照留在世界空间。仅游戏竖屏会再按宽高比等比缩放画面。非游戏渲染仍为默认无偏移姿态。

`verify-mumu.ps1 -Game` 对实际首帧的 Wang 状态、GPU 回读与声音进行检查。隔离测试另启 `-ReferenceGame` 的固定输入断言：24 步向右到 x=1.92，拾取分数变 1 并隐藏首颗目标，再重置。随后由 ADB 实际注入触摸，不用固定向量代替触摸验证。`-AuthorPortrait` 则在独立副本中把第一颗目标的 x 从 2.2 改为 0，重新编译竖屏包并检查在起点不移动即可拾取。

## 预烘焙场景

统一入口遇到引用本地 GLB 的节点时，在构建机上解析其选定网格，按场景设置位置、材质、旋转、染色等，并把结果通过 `-BaseScene <.bemesh 绝对路径>` 交给 APK 打包器。APK 内只存 `assets/base.bemesh`，不打包原始 GLB 或运行时解析器，不将顶点展开成 Wang 源码。纯基础几何的旧入口仍用 Wang AOT `player_geometry()`。两个入口共享 JNI 初始化、Wang 行为状态机和 GLES 渲染路径。

指定 `-BaseScene` 后必须提供有效数据。打包检查 BE2 格式和纹理层数，记录长度和 SHA-256；初次建立 GL 上下文时按记录精确读取、复算摘要、复用签名更新的场景校验器。缺失、截断、尾随内容、摘要错误、非法浮点、行为表或纹理不匹配均不回退到基础几何。GL 上下文重建使用活跃版本的内存数据，不逐帧读盘。MuMu 安装脚本独立读取 APK，复验 GPU 入口日志中的场景摘要、长度和真实三角形数。

场景仍受 BE2 上限约束，独立热更使用单层场景，配套的多层模型走 BE4。只支持静态网格；不在 Android 上解析源 glTF 的场景树、骨骼、动画、纹理或 PBR。

## BEP1：按应用验签

项目构建使用**最终安装包名**绑定 BE1、BE2、BE3、BE4、BE5。构建时把 ID 固定到宿主，启动时与 Android 包名比对；独立通道与 BE4 的网络入口、开发源和冷启动缓存使用同一验证器。网络响应不能指定应用 ID。`-DevelopmentFeed` 项目签名使用加上 `.dev` 后的完整包名，而非正式包名。引擎场景示例不带 `-Game`，只接受旧的无范围签名。

- 清单仍是无换行 ASCII `BE<类型>:<版本>:<小写 SHA-256>:<签名>`。项目签名输入为 ASCII `BEP1:<applicationId>:BE<类型>:<版本>:<小写 SHA-256>`，ECDSA P-256 / SHA-256，P1363 的 64 字节签名转为带填充的规范 Base64。应用标题、安装版本、构建号不参与。验证失败不尝试其他格式，也不会提升已接受版本。
- 工程更新文件、分块、候选代和版本记录在 `no_backup/BEP1/` 中；不读取、迁移或删除旧项目更新目录。首次改用 BEP1 的项目需重新签发更新源，另用空目录发布新根，不在旧无范围头上覆盖发布。无项目示例保持原目录。应用私有存储与签名不能防止具备同等本地权限的恶意篡改。
- BE4 可直接指定 `-Project` 获取工程图与 ID；独立通道发版显式传 `-ApplicationId`。例如在已有受控 P-256 签名对象 `$signer` 的会话中任选所需模式：

```powershell
$id = (& ./tools/player-identity.ps1 -Project build/garden-v2).applicationId
& ./tools/publish-bundle.ps1 -Project build/garden-v2 -Signer $signer -Version 1 -OutDir build/feed-garden
& ./tools/publish-player.ps1 -ApplicationId $id -Signer $signer -Version 1 -Texture ./build/atlas.betex -OutDir build/feed-images
```

MuMu 复验使用一次性签名密钥和测试应用，不访问公网、不修改设备系统音量，各脚本串行运行：

```powershell
pwsh -NoProfile -File ./tools/android/verify-mumu-game.ps1 -Project build/islands
pwsh -NoProfile -File ./tools/android/verify-mumu-sprites.ps1 -Project build/garden-v2 -Independent
pwsh -NoProfile -File ./tools/android/verify-mumu-sprites.ps1 -Project build/garden-v2
```

## 私有滚动日志

普通 Android 玩家在自身 `getNoBackupFilesDir()/logs/` 下记录生命周期、GPU 初始化、资源激活与拒绝、音频不可用等事件。每行有本地带偏移的时间戳、级别、固定事件和一个整数，**不是**把 logcat 或异常堆栈原文复制到文件。不保存用户输入、路径、URL、应用标题、响应体或密钥，不申请外部存储权限，不上传。示例：`2026-12-12T22:00:00+08:00 I BUNDLE_ACTIVE value=2`。

按进程新建，跨本地日期或追加含换行的 UTF-8 记录将超过 5 MiB（5242880 字节）时轮换。保留当前加 7 份归档，仅清理由本格式命名的文件。单写者后台执行，排队最多 256 项；存储不可用、队列满或进程被立即终止可能丢失记录，不能替代崩溃转储或可靠审计。

`pwsh -NoProfile -File tools/android/test-logs.ps1` 跑桌面 JVM。下方 2D 专用 APK 在隔离私有子目录用同一写入器测 UTF-8 精确满 5 MiB，下一行 7 字节换文件、模拟本地跨年/进程/时钟回拨、仅保留 8 个本格式文件、无关文件不动、目录不可写；不改系统时间。另读实际私有日志核实 CREATE、RESUME 和 GLES_READY 及每行格式。MuMu PID 35934 的 live.log 中 `BELogProbe ... production=1`。普通 APK 的 DEX 检查启用 PlayerLog、不含 LogProbe 或 RollingLogTest。

## 原生预编译变体迁移实验

只用于两个受信参考项目。**不是安装后下发代码**。测试脚本为原版和改动后的 Wang 游戏分别构建原生库，二者预先链接在同一开发签名 APK 内。使用专用随机包名，禁用网络、发行密钥与 AAB。没有对外运行时开关。普通 Android 玩家不含第二个库、迁移探针和入口。

```powershell
pwsh -NoProfile -File tools/android/verify-mumu-variant.ps1 -Profile demo2d
pwsh -NoProfile -File tools/android/verify-mumu-variant.ps1 -Profile demo3d
```

在模拟线程按 tick 360/540/720 依次切换、故意破坏候选快照、切回。先验证两次序列化完整状态字节一致，再检查零步的 68 项输出（仅分数输出偏移 700，非改写存档）和 2D 批次。拒绝时复核旧状态未变。2026-12-12 MuMu Android 15 x86_64：

- `build/android-variant/3ad6cd5543664399adf98feda9c94e9f/demo2d/`，PID 35934，20→720，坏快照保持 750，760→60，x=64.7667。
- `build/android-variant/565353e7c56241cb84e533430cd90f57/demo3d/`，PID 35616，0→700，坏快照保持 700，700→0，x=0.08。两份报告均有 report.json、live.log、alternate.png 和 restored.png。

## HTTP(S) 传输与实装证据

显式的 `-UpdateUrl http://...` 打包时给出一次明文风险警告。清单、目录和分块均只能从指定协议、主机、端口、基路径取回。Android 网络策略默认禁用明文，只对选定主机例外，不包括子域。拒绝带凭据、查询或片段的地址；HTTP 和 HTTPS 均禁重定向。HTTPS 不回退 HTTP，使用系统证书验证。签名密钥依然必需；明文可被旁观、阻断，首次安装还可能被投递早期的合法内容。不要把验签视为加密。

以下脚本使用独立样本副本、随机临时包名、单条 adb reverse、回环地址。验证后只清理该包和隧道，不更改系统证书。启动 MuMu 实例 0 后执行：

```powershell
pwsh -NoProfile -File tools/android/test-transport.ps1
pwsh -NoProfile -File tools/android/verify-mumu-http.ps1
pwsh -NoProfile -File tools/android/verify-mumu-http.ps1 -RejectUntrustedTls
```

2026-12-12，MuMu Android 15 x86_64，真实网络路径而非 `-DevelopmentFeed`：

- `build/android-http/eea33e75f383497caaead9e9fcfacd7c/`：PID 34446 网取 BPK3 v1，拒绝同公钥错项目 v90，前后台恢复后同 PID 启用 v2 夜景、速度 3，复用 7 块仅补 1 块。移除端口后 PID 34692 冷启动第 0 帧从缓存恢复 v2，更新源报 ConnectException。见 report.json、live.log、offline.log、baseline.png、night.png、offline.png。
- `build/android-http/e2a9b412abf34556a91a145d81ade14d/`：PID 35130 连接内存生成、未受信任的 TLS 服务。服务收到握手，设备报 SSLHandshakeException，未激活资源，见 tls.log。这是证书拒绝测试，不是公网受信 HTTPS 成功证据。
- `build/android-http/d1301f9e89d24e65ae239f246debd70a/`：加入日志及变体测试后的普通网络 APK 再验，双 ABI 不含开发迁移库和探针，PID 36177 通过同一 HTTP 正负例，PID 36431 离线恢复。
- 另复跑文件通道 `build/android-recheck-03541d73c7/`：2D 的 sprites/rates.json 确认 1→3→4、缺块及坏包恢复、离线和 BPK2 重置至 2；3D 的 game/live.log 和 pixels.json 确认 21678→24750 三角形、触摸拾取保留以及签名有效但绑定错误的 v3–5 被拒绝。

## BE1 / BE2 / BE3 / BE5 资源更新

只有同时传 `-UpdateUrl`（HTTP(S) 根目录，建议 HTTPS）与 `-PublicKey`（P-256 SPKI DER 公钥文件）才启用网络权限。默认不联网，使用内置场景。前台启动、恢复及每轮请求结束 60 秒后在后台检查更新。各通道分别验 P1363 签名、递增版本、SHA-256 和数据格式：

| 通道 | 清单 | 资源 |
|---|---|---|
| BE1 | `manifest.txt` | `<sha256>.rgb`，三字节 RGB 覆盖启用 tint 的节点材质色 |
| BE2 | `scene.txt` | `<sha256>.bemesh`，最多 8650836 字节，21 个相机与光照浮点数、可选的 99 个行为浮点数、每个三角形 33 个浮点数；至少 1 个三角形，无表最多 65536 个，有表最多 65533 个 |
| BE3 | `texture.txt` | `<sha256>.betex`，BTX1 单图或 BTX2 数组，RGBA8 由上至下、按层连续；严格要求 12 + 宽 × 高 × 层数 × 4 字节 |
| BE5 | `audio.txt` | `<sha256>.beaudio`，BAK1，48 kHz 双声道 PCM16 LE，最多 64 个音效，每个 1–480000 帧；总长不超过 6 MiB |

通道各用一个私有 `AtomicFile` 保存清单及内容，回读验签通过才发布。重启先验缓存再尝试网络。损坏包不替换旧资源；清除应用数据会清除版本记录。此机制无法更新可执行代码，不是 YooAsset 全功能实现。

### GLES 材质绑定

`-Texture` 接受单张 PNG、调色板 JSON 或 `be.layers/1` 描述符（例如 `assets/warm.layers.json`）。构建时把纹理写入 APK 的 `assets/base.betex`，未传入时用 1×1 白图。BTX1 用两个小端 uint32 表示宽高，深度 1；BTX2 用两个小端 uint16 表示宽高、一个 uint32 表示层数（2–64）。宽高各 1–2048，合计最多 4194304 个像素。下载时在分配像素缓冲前检查头部、再检查实际长度。

单图、白图和多层都只创建一个 `GL_TEXTURE_2D_ARRAY`，使用 `glTexImage3D` 上传。仅在版本切换或上下文重建时上传，替换后删除旧对象，所有三角形共用一次绘制。顶点的第 11 个浮点数表示整数绑定码 `actor × 1024 + material`。角色槽号 0–16，0 表示静态绑定。材质码 0 无贴图、无动画、无染色；1 使用第一层并旋转、染色；其他合法码为 `256 + 4 × layer + 2 × tint + spin`（256–515）。非零槽必须使用 256–515，不能使用 0、1 的简码。每个三角形的三个完整绑定码必须相等。层号 0 不采样，1–64 对应数组下标 0–63；旋转和染色互相独立。着色器在动画前先减旋转中心，按法向绝对值最大轴 X/Y/Z（平局依此顺序）取 zy/xz/xy 平面，线性过滤、每世界单位重复一次，Alpha 表示调制强度。

独立 BE3 可安装多层数组；独立 BE2 场景最多引用第一层，即使当前数组有更多层也不例外。需要第二层以上的内置场景只能离线运行或使用 BE4 整包更新。启动时校验 JNI 返回的实际几何与内置层数。BE4 对签名新包和离线缓存都校验场景与数组是否匹配，缺层时不替换旧代或重置动画。

## 事件音频

`-Audio assets/player.audio.json` 在构建时导入声音，签名 APK 仅包含 `assets/base.beaudio`。不带音频时静默，照常支持签名热更。播放器不自动发声。点击或空格播放 1 号音效，长按或数字 2 播放 2 号；有行为表时同时派发主、次事件，无表时仅点击切换动画暂停状态。缺失 ID 静默。BAK1 必须从 1 号开始，按 ID 严格递增至多 65535，逐段验证帧数和剩余字节，拒绝截断和尾随数据。

输入事件在渲染线程按当前完整版本选择音效，专用线程用 Android `AudioTrack.MODE_STATIC` 复制单个片段。最多 4 个等待或正在播放的声音，满额时丢弃新请求。换代不打断旧声音；退入后台则停止并释放，恢复后不重播。设备创建或写入失败记录警告，不阻止绘制。普通运行不修改系统音量；开发测试源和 `beProbe` 会将每个测试声轨的增益置零。验证器检查真实播放头推进，不以 PCM 摘要代替播放，也不证明扬声器实际发声。

## BE4 整代更新

构建时显式启用 `-Bundle`，同时指定 HTTP(S) 根目录和 P-256 公钥，应用只轮询 `bundle.txt`，不再分别轮询 BE1/2/3/5。下面使用示例地址，发布时应替换为自己的更新源：

```powershell
pwsh -NoProfile -File ./tools/player.ps1 android -Texture assets/player.texture.json -Audio assets/player.audio.json -Bundle -UpdateUrl https://assets.example.org/game -PublicKey ./release/public.der
```

- 根签名绑定版本与目录 SHA-256；BPK1 的 `.becat` 按固定顺序列出颜色、场景、纹理和可选音频的分块摘要。没有 BE5 行的版本使用包内基线，不沿用上一代声音。拒绝降版、同版异哈希、格式不合法或未达到灰度条件的更新。灰度桶在首次使用时均匀随机生成并持久化，范围 0–9999。回滚必须用更高版本重新签发。
- 缓存位于应用私有非备份目录，按来源 URL 和公钥隔离。每个 256 KiB 块（末块可不足）在下载和复用时都检查长度及 SHA-256，验过即落盘，断点粒度为整块。64 MiB 预算包含活跃代、下载中代所需的去重块以及一个临时写入块；下一代开始及提交后回收无引用块。该预算不含解码后内存、显存及小型签名描述符。
- 下载线程验证完全部资源后，渲染线程先分配 VBO 和纹理，均成功才原子替换 `active.bpk` 并在同一帧切换场景、颜色、纹理与音效表。该文件是签名索引与目录的组合，活跃块被固定，无需再持久化一份拼接副本。离线重启时复验描述符和每个块；发现坏块可由同版同哈希源补齐。

### BPK2 命名资源图

统一入口的 `-Graph` 选择内置资源，不可与 `-Scene`、`-Texture` 或 `-Audio` 混用。加 `-Bundle` 可让同一个选择同时作用于更新。示例仅说明参数，发布前须换成自己的源和公钥：

```powershell
pwsh -NoProfile -File ./tools/player.ps1 android -Graph assets/player.graph.json -AssetGroup quiet -Bundle -UpdateUrl https://assets.example.org/game -PublicKey ./release/public.der
```

- 底层 APK 打包器仅在 `-Bundle` 时接受非空 `-AssetGroup`。显式选择必须命中完整包，不能退回默认或接受 BPK1；留空则跟随最新签名目录的默认包，也可读取原 BPK1。非空选择参与缓存目录哈希，避免同应用换配置时误用旧版本或灰度桶。选择与灰度都不是访问控制。
- 下载线程先验签并检查整个目录，再获取任何分块。BPK1 上限仍为 8192 字节；BPK2 上限 262144 字节、512 个节点，每个包最多引用 32 个不同的前序节点。资源与包共用 ID 空间；按行合并依赖，不递归展开。菱形引用同一资源 ID 只记一次，同种资源的不同 ID 即使字节相同也冲突。同一分块摘要的长度在全图必须一致，未选节点也要校验。
- 默认包和选定包均须有 BE1、BE2、BE3。仅按该顺序和最后可选的 BE5 取选中包依赖；只保留活跃与下载中的选中分块，沿用 64 MiB 预算。目录和签名索引保存在 `active.bpk`，冷启时重新验签、解析选择和校验块。无 BE5 时恢复内置声音；要完全静默还需使用不含内置音效的配置，例如样例 quiet。

### BPK3 / BPK4 在线速度、配色与粒子

启用 `-Bundle` 的工程可读取 BPK3/BPK4。发布端 `tools/publish-bundle.ps1 -Project` 将速度和默认包一起签入 BE4；`palette=1` 选 night，0 取资源图默认。客户端没指定 `-AssetGroup` 时跟随签名默认包，显式指定时固定选包但仍接收新速度和粒子。首包使用的工程配色不是选包锁。独立资源通道不能修改这些参数。未配置源的 APK 只使用内置设置。

- 没有粒子文件时首行为 `BPK3:<rollout>:<defaultGroup>:<speed>`，速度限一个 ASCII 字符 1–4。其余图规则、预算同 BPK2；必须验过最终包名的 BEP1 签名。错误速度在下载分块前拒绝。仅改速度时仍更新目录与版本，同摘要的资源块重新校验并复用。
- 有粒子文件时使用 [BPK4](live-particle-settings.md)。下载线程在读取新目录和冷启缓存时都校验十项参数、精简包限制和 2D Canvas 约束。GL 线程经 JNI 准备候选，提交成功才接管新句柄；失败不释放原句柄。复验用 `pwsh -NoProfile -File tools/android/verify-mumu-particles.ps1 -Live`，仅在获准且空闲的 MuMu 上运行。临时开发包使用自身文件源，不模拟系统断网；断源冷启由移走测试包的 `bundle.txt` 完成。
- 下载线程不持有 Wang 句柄。GL 线程在候选 GPU 资源准备完成后，经 JNI 调用 `BEGameSpeed` 修改现有 Session；若提交失败，先恢复原速度再继续。确认后才使用本帧的模拟步数。换代不重建会话，不补帧；切回 BPK1/BPK2 会恢复编入 APK 的速度，不一定是 1。
- 冷启只在本地验签及缓存检查期间暂缓游戏计时，不需要等网络；通过后按已签参数开新局，不把旧会话当存档恢复。测速探针仅限开发构建，比较 Wang 实际输出的帧计数差和本次 60 Hz 步数，不以屏幕刷新率代替玩法速度。

复验用 2D 示例和随机包名，刻意编入速度 2 以区分恢复默认与固定回到 1。签名用临时密钥，源在测试应用私有外部目录，不改工程：

```powershell
pwsh -NoProfile -File ./tools/android/verify-mumu-sprites.ps1 -Project build/garden-v2 -Settings
```

## 场景行为表

`assets/behavior.graph.json` 的 main 与 night 共用几何、材质和声音，只有场景内的行为表不同。BE2 独立场景和 BE4 整包均支持此表。它随场景验签，不加载脚本或可执行代码。第 21 号浮点数为 -16777216 时，先验证表键、初始状态和最多 12 行状态，要求各字段为范围内的整数、ID 严格递增、非零目标存在、超时与后继成对、未用行全部为零；真实顶点从索引 120 开始上传。无表则从 21 开始，保留原动画。

GL 线程收取触摸与按键事件，并按前台经过时间以 60 Hz 计时，保留小数余量；每帧最多处理 240 个 tick，不补算后台时间。每次经 JNI 调用 Wang AOT 的 `player_step`。遇到超时，按新状态行继续消费剩余 tick。主、次事件立即请求重绘，不暂停动画。当前相位控制旋转，非 -1 的颜色覆盖 BE1 染色值，抬升量从毫米换算到世界单位，仅平移旋转组，不改变纹理坐标。

同一进程内成功切换场景时，仅当表键相同且新表仍含当前 ID，原样保留 ID、已过 tick 数和相位；缩短的超时在下一 tick 才能生效。其他情况从新表初始状态起步。替换失败、只更新颜色、贴图或声音不会重置游标。离线冷启从验签缓存的初始状态开始，不继承内置场景或上次退出时的游标。

## 实测边界

2026-12-12，MuMu BPK3 隔离测试（`build/android-bpk3/`）：

- PID 25668 每一步的 Wang 帧计数：v1 从 56 到 57；同包有效签名但速度为 `03` 的 v90 被拒于取块前，缺块的夜图 v91 未激活。随后 v2 仅改速度，8 块全复用，从 417 到 420；v3 夜图复用 7 块补 1 块，从 777 到 781。回放 v1 被拒。
- 断源冷启 PID 25943 的首个非零模拟批次从 0 到 8（两步 × 4）。接回源后 BPK2 v4 恢复编译速度 2，一步从 948 到 950，未重开。见 `rates.json`、`live.log`、`offline.log`、`default.log`。
- 实际截屏的青色地板采样数依次为 1881、1880（坏包后）、1876（变速后），夜图、离线和恢复默认速度时的紫色采样数分别为 1879、1886、1867。见 `pixels.json` 及同名 PNG。结果来自模拟器和隔离本地更新源，不代表公网 CDN 或 Arm64 真机验证。

2026-12-12，MuMu BEP1 实际验签及断源复验：

- `build/android-bep1-game/`：PID 22860 加载 v1，其他包 v90 和无范围 v91 的 BE4 根使用相同密钥和相同目录摘要 `f61bcebc…`，均因签名被拒。正确 v2 于第 843 帧激活，保留拾取状态。断源后 PID 23228 从首帧恢复 v2。
- `build/android-bep1-channels/`：PID 24095 的四个独立通道均验过 v1，各自收到同密钥、同内容摘要的错误应用 v90 与无范围 v91，仍保留 v1。随后接受 v2，PID 24387 离线重新验过四个 v2。屏幕青色采样命中数依次为 1873、1870、1875，切到正确夜图后紫色命中 1881，冷启命中 1888。
- `build/android-bep1-sprites/`：PID 23415 于第 2517 帧切换签名图集，保留 tick 2057、288 分、等级 2 和待选择升级状态，继续通过触摸选择和坏图检查；PID 23898 离线恢复 v2。三个目录均有 `live.log`、`offline.log`、`pixels.json` 和设备截图。

以下并存测试记录首次从 1.0.0 到 1.0.1 的安装包字节；后续同版本重打应以 `build/android-projects/<id>/report.json` 和 `build/android-identity/current/coexistence.json` 的最新回读为准。

2026-12-12，MuMu Android 15 x86_64：garden 1.0.0 (1) → 1.0.1 (2) 的 UID 保持 10081、`firstBuild=1`，升级后 APK SHA-256 为 `A7BEFB1223B06FB7A61874130A3A1764109B845867367B4389DF7592257F6336`。islands 1.0.0 (1) 保持 UID 10083，升级前后 APK SHA-256 均为 `6C8A417E8495BDCADA85604A1C520E8F43C2586B1022BE7DAE6C221C9C11F940`。两包各自读到独立私有目录的初版探针，并且不重装冷启动后的 GLES 读回分别为 `d6b54673 → b0b34779`、`6d3e156d → 662f68a5`。证据为 `build/android-identity/coexistence.json` 以及 `reopen-garden/`、`reopen-islands/`。另一个已卸载的静态测试包回读版本 255.255.65535 (9999)，标题含前导 @、中文、单双引号、尖括号、百分号、双空格、反斜线和星形符号，逐字一致，见 `build/android-static/report.json`。

以下早期游戏样例的哈希和路径对应引入独立工程身份之前的测试快照，不是上面两个项目的当前交付包。

2026-12-12，MuMu Android 15 x86_64，`-Project build/game2d` 的 2D 开发签名主包本地和设备 SHA-256 均为 `2CF59DE2D460509BC89781069AA56704AE17A17452AF912A02CF306213054981`。PID 20063 冷启 185 ms，GLES 3.2 实际绘制 2560×1440，第 0、24、119 帧分别以一次实例化绘制提交 117、117、124 个精灵。两次 GPU 读回散列 `d6b54673`、`b0b34779`。前 120 帧渲染线程平均 CPU 417 μs，平均提交间隔 16.458 ms，总 PSS 27607 KiB。见 `build/android-sprites-validation/report.json`、`mumu.png`。另用新宿主重新打包 3D，PID 19844 实装验证 21678 三角形及两个声音通过，报告在 `build/android-sprites-regression/report.json`；未改动 3D 交付 APK。

2D 开发测试包 PID 20242 通过向右 24 步 x≈82.4 的 JNI 探针，实际拖动 x 从 64 到 92.36667。右上重置后自然进入升级，游戏停在 tick 2057，288 分、2 级、8 HP、23 击杀、场上 9 个敌人。渲染第 2523 帧由 main 切到 night（BE4 v2，复用 7 块、补取 1 块），保留上述状态与升级选择。点按中间的 ARMOR，HP 变为 10，继续到 tick 2058。两份签名有效、长度与图集相同的 BTX1 256×1024 和 BTX2 256×512×2 被拒绝。撤走更新源后 PID 20737 在首帧恢复 v2 夜景。1950 个屏幕采样点中，移动时青色命中 1916 点，换图后紫色命中 1845 点、拒绝坏包后 1836 点、离线冷启 1891 点。证据见 `build/android-sprites/` 下的 `live.log`、`offline.log`、`pixels.json`、`moved.png`、`upgrade.png`、`swapped.png`、`night.png`、`retained.png`、`reset.png`、`offline.png`。测试包已卸载。

2026-12-12，`-Project build/game3d` 的开发签名主包通过 MuMu Android 15 x86_64 实装。设备与本地 APK SHA-256 均为 `EFF9D734D72EDC6E80A1A14B019607517DD040E181DA7CA40B37F6FF2C239F96`。PID 18159 冷启动 221 ms，2560×1440，内置 BE2 为 2861580 字节、21678 个三角形。第 0、24 帧 GPU 读回散列 `6d3e156d`、`32aa1c7d`。前 120 帧渲染线程 CPU 均值 140 μs，平均提交间隔 16.557 ms，进程总 PSS 41358 KiB。空格、R 触发的两条零增益声轨均播放完成。见 `build/android-validation/report.json` 和 `mumu.png`。这是模拟器提交探针，并非显示帧率或真机测试。

独立游戏开发包 PID 18819 在 MuMu 接收左侧滑动和右侧点击，到达 x=3.1，分数 0 → 1，首颗目标隐藏；第 605 帧以 BE4 v2 切到夜景（21678 → 24750 个三角形，复用 3 块、补取 13 块），保持位置、分数与目标状态。已签名的 v3 槽号 17、v4 材质余数 516、v5 三角形内绑定不一致均被拒绝。触摸镜头和重置有效，撤走更新源后 PID 19146 首帧从缓存恢复 v2 并开新局。`build/android-game/` 内含 `live.log`、`offline.log`、`pixels.json` 与 `spawn.png` 至 `offline.png`。屏幕采样避开 HUD：首颗目标区域 273 个采样点命中数从 273 降至 0，换景及坏包后均为 0，重置后恢复为 273；地板区域红绿通道差之和从 -3334 到 5467，坏包后仍为 5467。

改动项目 Wang 代码的独立竖屏包 PID 19325 以 1440×2560 绘制。起点未移动，触摸拾取使分数变为 1，剩余目标可见；见 `build/android-game-portrait/live.log`、`collected.png`。两种临时包均已卸载。

2026-12-12，MuMu Android 15 x86_64 实装 `assets/models.graph.json` 主包，设备与本地 APK SHA-256 均为 `F237E961C84A7DAC04155C668AB86FBB80052333BFDDE081377A20D08E04D2F6`。运行时内置场景 1793832 字节、13586 个三角形，SHA-256 `5A7940916CB75B6B17F8D0E73ABDE7E429A14FF52FD6CB6CB8CA3BF963470E5C`，与烘焙结果一致。PID 15961 冷启动 186 ms，2560×1440，前 120 帧平均提交间隔 16.538 ms，渲染线程平均 CPU 59 μs，总 PSS 31863 KiB。两次 GPU 读回 `f77192dd`、`58a6ee4e`；状态 10 → 20 → 30，两个零增益声轨完成。旧模型演示正面图为 `build/android-validation/front.png`，该目录报告和 `mumu.png` 随最新一次安装验证刷新。

独立开发包使用相同首包场景和贴图。PID 16542 点击进入状态 20，内置模型与签名 v1 的截图逐字节一致。第 603 帧 v2 只替换顶点数据（相机、光照、行为、纹理和颜色不变），13586 → 16658 个三角形，复用 3 块、补取 9 块，保留游标 `(20,264,337)`，观察到 826176 个像素变化。第 724 帧 v3 使用完整 night（FOV 44，场景 SHA-256 `C621B67E9C9512BB6DE142F585BB518A2A0DCA38E0E8478260FAE6A698A2E16D`），复用 11 块、仅取 1 块，保留 `(20,385,337)`。已有效签名但首顶点为 NaN 的 v4 被拒绝，截图与 v3 一致。移走本地测试源后 PID 16783 在第 0 帧恢复 v3，初始状态 30。查看 `build/android-models/` 下的 `embedded.png`、`v1.png` 至 `v4.png`、`offline.png`、`live.log` 和 `offline.log`。测试结束后已卸载临时开发包。

2026-12-12，MuMu Android 15 x86_64，行为图基础几何开发签名 APK 验证设备端哈希一致；冷启动 199 ms（PID 14227）。模拟器报告 OpenGL ES 3.2、Adreno (TM) 640，32 三角形、2560×1440，120 帧采样跨度 1962 ms、平均提交间隔 16.489 ms、渲染线程平均 CPU 50 μs、总 PSS 25287 KiB。内置 53020 字节的 BE5 音效表，空格与数字 2 触发的零增益声轨播放头分别到达 5952 与 7296 帧。内置 8×8 双层纹理，首次 GPU 局部读回散列 601b828（无纹理基线 bb6c0bf7），24 帧后变为 3fcf3d32。JNI 行为向量通过，初始状态 10，空格转入 20，数字 2 转入 30，均未暂停。这是包含两次读回的模拟器提交探针，不是屏幕显示帧率，也不代表真机性能。

隔离开发包使用 ADB 投放签名资源：同一 PID 下，BE2 将场景从 32 改为 26 三角形，BE1 更新颜色。暂停旋转排除画面运动后，BE3 v1 全透明纹理截图与更新前一致；v2 棋盘纹理只影响主角。旧版、错通道、坏哈希均被拒绝，截图与 v2 一致。BE3 v4 增加未使用的第二层后画面与 v2 相同；此时推送引用第二层的独立 BE2 仍被拒绝。撤掉更新源、杀进程后，冷启动从缓存恢复 BE1 v1、BE2 v1、BE3 v4 和 BE5 v2。查看 `build/android-update/` 下的 `live.log`、`offline.log`、`updated.png`、`transparent.png`、`textured.png`、`array.png`、`retained.png`、`offline.png`。

同一独立通道测试包中，BE5 v1 在第 361 帧激活。播放 288000 帧长音效期间，第 481 帧切换至 v2，后续空格触发 v2 的 72000 帧音效。两条声轨播放头分别到达终点，新音效先结束。缺失的 2 号 ID 没有触发；错误通道、旧版本和坏哈希均未覆盖 v2。长按触发 v2 的 9600 帧音效。播放中退到后台实测释放 1 条声轨，撤掉源、冷启后再次播放 v2 成功。

BE4 隔离包使用本地测试源。v2 缺最后 64284 字节的 BE5 音频块时 v1 画面保持不变；移走已下载的源块并强停应用，重启后复验 5 块、只补取 1 块。第 120 帧从 v1 切到 v2（26 三角形、`2CE3FF` 染色、256×256 棋盘纹理、两段新音效），进程未重启。v3 哈希不符、v3 签名正确但音频首 ID 错误、灰度为 0 的 v4 均未覆盖 v2；撤掉源后冷启恢复 v2。再以不含 BE5 的 v5 回滚，音效 2 从 9600 帧切回内置的 7296 帧。证据见 `build/android-bundle/` 下的 `interrupted.log`、`live.log`、`offline.log`、`rollback.log`、`v1.png`、`interrupted.png`、`v2.png`、`retained.png`、`offline.png`。

BPK2 使用两个同包名、同来源与同公钥的隔离测试 APK 覆盖安装，不在设备上清数据。目录 9463 / 9467 字节，均超过旧上限。指定 quiet 时，源没有音频块，PID 10198 仅下载 3 块；测试图 v2 改变 quiet 颜色，复用 2 块、补 1 块。冷启 PID 10442 仍安静。换为空选择后未读取 quiet 旧缓存；PID 10601 从签名默认 main 的 4 块切到 night，复用 3 块、仅下载新色块，冷启 PID 10816 恢复 night 并完成 7296 帧次音效。暂停动画后，两种配置都验证了坏块截图等于 v1，补齐后变化，未选节点非法时保持 v2；指定包缺失或只收到 BPK1 也拒绝。查看 `build/android-graph/quiet/`、`build/android-graph/default/` 下的 `live.log`、`offline.log`、`v1.png`、`corrupt.png`、`v2.png`、`retained.png` 和 `offline.png`。测试源是独立签名的本地目录，不是线上分发。

多层测试用发布脚本从 `assets/layers.graph.json` 生成主图，再用同一临时公钥对应的签名切换默认包。PID 12295 于第 361 帧从 main 切到 night，复用 3 块、只补取 1 块。除第 2 层像素外输入一致。暂停旋转后逐像素比较两张 2560×1440 截图：86825 个像素改变，位置范围 (1332,314)–(1700,813)。用已烘焙相机矩阵独立投影第 2 层金字塔的 6 个三角形，允许 1 像素边缘误差，范围外改变 0 个像素。缺层、BTX2 层数非法、同一三角形绑定码冲突三种已签名坏包全部拒绝，保留截图与 night 一致；撤掉源后 PID 12523 冷启恢复 v2。结果见 `build/android-layers/` 的 `pixels.log`、`live.log`、`offline.log`、`main.png`、`night.png`、`retained.png` 和 `offline.png`。

行为测试分别运行整包和独立单层场景两个隔离包。BE4 进程 13258 点击从状态 10 转入 20，第 361 帧切换 main → night，复用 3 块，仅补取场景块；游标 `(20,75,284)` 不变，颜色由 `34D399` 改为 `A855F7`、抬升由 350 增至 700 毫米。目标不存在、超时不配对、尾部非零三份已签名坏表全部拒绝，保留截图与 night 一致。长按转入 30，120 tick 后回到 10。撤掉源后进程 13538 冷启于 30，年龄和相位均为零。独立 BE2 进程 13720 切换时保留 `(20,99,259)`，同样拒绝三份坏表，离线冷启进程 14014 从 30 开始。查看 `build/android-behavior/bundle/`、`build/android-behavior/independent/` 内的 `live.log`、`offline.log`、`idle.png`、`primary.png`、`night.png`、`secondary.png`、`timer.png` 和 `offline.png`。

静态单对象隔离包实测 PID 15467，初始状态 8、速度 0，只有一个 12 三角形立方体，无纹理、音频。第 0 和第 24 帧局部读回均为 `847a0ab`，2560×1440 前台截图有 256296 个非清屏色像素；同一 APK 在默认动态模式下被拒绝。结果见 `build/android-static/report.json`、`mumu.png` 和 `stationary.scene.json`。

未验证：ARM64 真机安装、真实 HTTPS 分发、正式发行签名、商店上架。未实现：Vulkan Android 呈现、任意 Wang 工程无适配导出、任意资源类型、多场景同时驻留、块内 HTTP Range 续传。
