# 夕照决斗 · 全身 GLB 玩家

从 BlackEngine 仓根运行。需要桌面会话、本机 Wang release 编译器与 pwsh 7.7+。首次准备 GUI 缓存见[工程入口](README.md)。本次验证使用 macOS Apple M4、OpenGL、1280×720、[wang-gui v0.4.0](wang.lock)，Wang 可执行文件 SHA-256 为 `fb8343f68d1a7c92085274854b1aa102801a37c1d0320b291d6a7f54ffe73dde`。

```powershell
pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode play
```

按 Enter 开战，WASD 移动。接近敌人后分三次按 J，最后一招持续判定。命中停顿中可先按下一招或方向加空格闪避。等敌人攻击读条进入金色区，按 K 弹反，再按 J、J、J 追击。Q 时缓，E 局部时间场。黑白闪初始关闭，见[菜单与持久化](Menu.md)。`-Rigged` 可选[程序化持剑手](WeaponArm.md)。

## 角色从哪里来

[Warrior.glb](assets/Warrior.glb) 是用本仓 [Wang 美术源文件](art/Warrior.wang)、[动作](art/WarriorMotion.wang)和[纹理](art/WarriorSurface.wang)创作的同一名战士。两名角色共享只读资源，分别拥有姿态、时钟和骨骼矩阵。默认玩家无需建模软件、第三方角色或开机生成模型。

- 文件 732,944 字节，SHA-256 为 `d365ebe31496fd4276fc688d69943b311952a35936fd266ea2e95a0fd9f65b99`。两次重建摘要相同。
- 30 节点，29 关节，4,174 顶点，其中 190 个双权重，3,728 三角形。256×256 内嵌不透明 RGBA 纹理，UV0，线性过滤。见[独立网格、绑定与剑位检查](art/WarriorCheck.wang)。
- 9 段动作包括 Idle、Run、Slash、Rising、Finisher、Dodge、Parry、Riposte、Deflected。`Grip` 和 `Tip` 提供剑柄、剑尖的位置。玩家按最近六个进攻姿态生成刀光，弹反火花跟随两把剑。
- [角色清单](assets/character.catalog.json)使用 GUID `1055ac98bd9e47058243b89023f3f3b6`。在隔离副本中将文件移动到 `assets/Actors/Duelist.glb`，首轮复制 1 个对象，改名后复用 1 个，索引未变。损坏来源文件时导入返回 `Asset hash mismatch: duelist`，前一份 111 字节索引及已安装对象均未改变。运行时从 `character/duelist` 读取并核对实际字节与 WAL1 索引。缺失或损坏均在创建窗口前报告。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 asset gltf examples/ChronoArena assets/Warrior.glb --skinned
```

该命令检查[受支持的自包含 GLB](../../docs/gltf-import.md)，在本例实测 9 段起始姿态、65,536 纹理像素、每批最多 60 个关节时 1 个绘制批次。通用预检允许其他动画名称，决斗玩家还要求上述动作和挂点。通用组件见 [SkinnedMeshRenderer](../../packages/skinned-mesh/README.md)。只支持单个 skin，每顶点最多四权重。多 skin、变形目标、透明材质和完整 PBR 尚未接通。

## 增量无窗口检查

按[仓库规则](../../AGENTS.md#验证纪律)只选变化项。下例只测战斗逻辑改动涉及的 480 步输入回放。改骨骼绑定时将文件与过滤名替换为 `tests/FullBody.test.wang` 和 `ImportedWarriorFollowsOnlyAcceptedActions`。本批相关 Headless 全部通过后，才按需选择后面的 HD 场景。

```powershell
. ./scripts/guard.ps1
. ./tools/resolve-gui.ps1
$w = Get-Wang
$previous = $env:WANG_HOME
Push-Location ./examples/ChronoArena
try {
    $env:WANG_HOME = (Resolve-Path ./build/wang-home).Path
    [void](Get-BeGuiRoot -Editor $PWD.Path)
    $test = @('test','tests/PadReplay.test.wang','MixedReplayKeepsCommittedCommandsAcrossDisconnect','--strict','-j','1','-v')
    Invoke-BeProcess $w $test 60
    Invoke-BeProcess $w ($test + @('--native','--native-cache-dir',"$PWD/build/native-tests")) 75
} finally {
    Pop-Location
    $env:WANG_HOME = $previous
}
```

## 从输入到出招

[战斗状态](src/Combat.wang)决定接招和命中。[角色绑定](src/FullBody.wang)只消费已接受的动作。英雄使用 `worldTick`，对手使用 `enemyTick`。一次逻辑步最多产生一次通知。停顿不重放通知、不推进混合或刀光。在局部减速中，对手跟随自己的时间。上一次显示的局部姿态是打断混合的起点。父子变换合成后，关节世界矩阵乘逆绑定矩阵得到模型空间蒙皮矩阵。角色放置变换只应用一次。

[动画驱动](../../src/animation/SkeletalAnimator.wang)按逻辑步控制过渡，按作者的秒数采样动画。编辑判定窗口时，动作命中相位按[技能时序](SkillTiming.md)重映射。加载失败、时间倒退、跳步或非法姿态均有拒绝路径。采样不写回伤害或位移。

```powershell
pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode glb-proof
pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode skill-proof
pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode skill-keys
pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode candidate
```

[固定输入](src/BodyTrial.wang)使用普通 `Session`，共 167 帧、334 个输入步，零掉步。下表中的步从 1 开始，按键由测试注入。

| 路线 | 输入步 | 已接受的动作 | 结束状态 | 战斗哈希 |
|---|---|---|---|---|
| 跑动、三段、取消 | 1–32 持 D，33、40、54 按 J，80 按 A 和空格 | 33、47、61 出招，36、50、64 通知，39、53、67、73、79 命中，87–102 闪避 | 输入 106，世界 81，双方 HP 100 / 57 | 618282921 |
| 弹反、追击、三段 | 150 按 K，155、168、182 按 J | 154 弹反，随后 6 步停顿，161、175、189 出招，5 次命中，3 次通知 | 输入 228，世界 197，双方 HP 100 / 36 | 1970436389 |

- `skill-proof` 在隔离工程中预览并应用 7 个字段。无效的 5 批输入不覆盖之前的 18 个文件。终结技判定改为 5 次后，各次姿态对应 60、80、100、120、140 ms。弹反接三段再闪避共 7 次命中，哈希 2075449825，提前弹反失败分支 1916263610，主动进攻分支 1959412326。原生 251 帧，零掉步。
- `skill-keys` 通过 AppKit 合成键盘事件与离线手柄快照验证默认及改绑输入。214 步，1 次弹反，5 次命中，哈希 656576313。实体按键与控制器延迟未测。
- [独立候选](Candidate.md)只需 9 个文件。候选构建时 84 个模块、1,625 个函数。240 帧重放原有 480 步，哈希 28441775，轨迹 1367817846，攻击 2 次、取消 1 次、停顿 21 步，零掉步。关闭黑白闪时全屏脉冲为 0，6 次提示宽度检查通过。
- 后续弹反边界、重叠受击与着色器校验修复后，普通玩家严格检查 84 个模块、1,629 个函数通过。定向无窗口 VM 和原生回放均为 480 步、轨迹 1367817846、哈希 28441775。未重复构建独立候选。真实模型的无窗口测试覆盖 1,700 毫米边界成功、1,764 毫米落空，以及接触前一步或当步从 1,645 退到 1,701 毫米落空。错过的防御在接触步完整采样普通斩击。

## HD 原生画面

`glb-proof` 从 `GL_BACK` 读回，文件在 `examples/ChronoArena/build/body-*.png`。下表 CRC32 取自本机的像素字节。测试在同一窗口、同一时刻重绘对照并恢复，检查整帧 CRC、姿态和战斗哈希。跨驱动比对不要求硬编码相同 CRC。

| 输入步 | 姿态 | 世界步 | CRC32 |
|---:|---|---:|---:|
| 32 | 跑步 | 32 | 3780714266 |
| 34 | 跑步转斩击，混合权重 0.241664 | 34 | 609882078 |
| 36 | 斩击与第一次通知 | 36 | 2800130885 |
| 54 | 回斩 | 46 | 948007913 |
| 68 | 终结技 | 53 | 899666221 |
| 92 | 闪避 | 67 | 3320729862 |
| 154 | 弹反 | 154 | 1296979447 |
| 168 | 追击 | 161 | 4189569808 |

[对照检查](src/BodyProof.wang)统计 RGB 至少一个通道不同的像素数。每行只改变一个变量。

| 改动 | 第 32 步 | 第 36 步 |
|---|---:|---:|
| 英雄改用绑定姿态 | 40,077 | 34,032 |
| 只保留主权重 | 8,431 | 5,943 |
| 关闭投影 | 14,395 | 12,883 |
| 用绑定姿态投影 | 8,551 | 5,848 |
| 每批 60 关节降至 12，1 批拆为 3 批 | 0 | 0 |
| 去掉英雄的基色纹理 | 25,578 | 24,450 |
| 每次绘制独立切换着色器 | 0 | 0 |

第 34 步相比出招前姿态变化 37,911 像素，相比纯斩击姿态变化 43,919 像素。内置通用材质也有一帧 `body-standard.png`，切换绑定姿态和移除纹理分别改变 39,215 和 25,293 像素。

两条输入带之间额外做一次无呈现、非计时的受击对照。第 154 步玩家受击，第 155 步缓冲斩击，第 168 步还击命中。修复前去掉任一受击计时，火花总顶点数不变。修复后分别减少 75 个顶点，两侧受击提示可同时显示。相同战斗哈希 1843006396，`body-overlap.png` 像素 CRC32 为 531429531。上述 8 帧 CRC32 均未改变。

## 帧时间与实时时钟

```powershell
pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode glb-bench -SeparatePasses
pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode glb-bench
pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode probe
```

同一 M4、HD 窗口、每帧两个固定步，关闪、无读回，预热 167 帧再采 167 帧。以两次 `gui.present` 返回之间的 CPU 时间作为整帧间隔。下表为同一个原生程序在增加实时启动诊断前的交替对照。A 各次绘制分别绑定，B 默认在同一作用域内提交，保留原绘制次数、材质和阴影。四次轨迹一致，零掉步，零帧超过 16.67 ms。

| 顺序 | P50 ms | P95 ms | P99 ms | 最长 ms | 超 8.33 ms | 双人姿态 P95 ms | 角色提交 P95 ms |
|---|---:|---:|---:|---:|---:|---:|---:|
| A1 | 7.447 | 10.993 | 12.156 | 12.277 | 25/167 | 0.135 | 1.229 |
| B1 | 6.759 | 8.334 | 9.085 | 9.701 | 9/167 | 0.136 | 0.366 |
| B2 | 6.741 | 8.739 | 11.296 | 11.719 | 13/167 | 0.139 | 0.372 |
| A2 | 7.554 | 10.504 | 11.529 | 12.879 | 26/167 | 0.138 | 1.249 |

`probe` 走前台实时路径。一次排查在第 36 帧见到 69.984 ms 间隔，前一帧提交前用时 6.006 ms，呈现调用 0.601 ms，随后至下一次轮询完成间隔 63.377 ms。没有证据将这段时间全部归给某个系统调用。现输出 `other_us`、`poll_us` 分项。首次绘制战斗快照后才开始累计墙钟，[实时步进器](../../docs/fixed-tick.md)最多执行 8 个完整步。重放 69.984 ms 输入后保留 3.317 ms 余数，200 ms 卡顿仍按上限丢 16 个整步。旧回放的步进策略保持不变。

最终两次前台空闲运行各有 361 帧获得焦点，各取 300 个间隔，未触发丢步。首次绘制与呈现调用分别为 39.835 / 2.580 ms 和 54.407 / 3.655 ms。两组 P50 / P95 / P99 / 最长间隔分别为 6.953 / 8.567 / 10.235 / 14.248 ms 和 7.252 / 9.022 / 9.887 / 10.132 ms。长等待没有再次出现，根因仍待复现。

## 引擎回归与范围

```powershell
pwsh -NoProfile -File ./tools/be.ps1 test Animator
pwsh -NoProfile -File ./tools/be.ps1 test SkinBatches SkinTextures SkinUpload SkeletalAnimator
pwsh -NoProfile -File ./tools/be.ps1 test FixedTick:Stepper
pwsh -NoProfile -File ./tools/be.ps1 test FixedTick:DroppedFrames
```

Animator 的 88 条借用写入、6 条借用逃逸以及 Timeline 的 25 条诊断均已清零。Animator 相关 24 项、骨骼播放与上传 22 项、上述步进器 10 项在 VM 和原生均通过。直接调用方 PhysicsDebug、Preview、Cinematic 的定向动画用例也通过。它们各自完整入口仍有本次动画模块以外的严格诊断。详见[接口契约](../../docs/interface-lock.md)和[所有权记录](Ownership.md)。

只验本机 HD。无 GPU 完成时间、真实显存回收量、实体手柄或屏幕光子延迟数据。当前显示环境 60 Hz，持续 120 Hz、光敏合规、Windows、Linux 和移动端均未验证。
