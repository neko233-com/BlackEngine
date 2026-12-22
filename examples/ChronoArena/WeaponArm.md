# 持剑手与动作混合

从仓根运行。交互模式按 Enter 开战，D 接近敌人，J 出刀，命中停顿中按 A 和空格向后闪避。验收模式读取工程默认的 PlayerStrike v3 和默认绑定，复用同一玩家的 Step 与绘制路径。

```powershell
pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode play -Rigged
pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode arm-proof
pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode replay
```

## 时序

- [ArmTrial](src/ArmTrial.wang) 通过输入映射提交 D、J、A 和空格。玩家先消费输入，再将前后两个状态传给 [WeaponArm](src/WeaponArm.wang)。移动请求在 Step 内被清空，跑动必须依据实际位移。首次 HD 回读在第 32 步发现仍显示待机，已改为断言片段编号。
- [ArmClips](src/ArmClips.wang) 以关节局部角度绘制待机、跑动、斩击、闪避、回斩与终结。肩、肘和腕的变换驱动原有三维模型、刀柄与投影。斩击以 ActionTiming 对齐第 6 个参考姿势，动画一帧为 10 毫秒，世界步为 1/120 秒。双击、终结和格挡保留专门的刀角曲线。
- [RigPlayback](../../packages/asset-library/src/RigPlayback.wang) 在切换时锁存上一拍的局部姿态，再混合新片段。跑动切换用 5 步，出刀最多 3 步且不晚于首次接触，闪避用 3 步。世界停顿期间调速、重复观察和绘制都不推进混合或重发刀光。伤害只由 Combat 决定。

## Apple M4 原生 HD

2026-12-22，1280×720 OpenGL，Wang release FB8343F68D1A，GUI v0.4.0。索引复用 4 个对象。固定 32 帧、64 输入步、57 世界步、零掉步。各行取同一时间、同一角色和相机，仅切换持剑手姿态，保存为 `build/arm-<输入步>.png`。

| 输入步 | 世界步 | 动作 | 固定手臂 CRC32 | 动画 CRC32 |
|---:|---:|---|---:|---:|
| 32 | 32 | 跑动 | 974918710 | 992839545 |
| 36 | 36 | 斩击通知 | 2650274146 | 2166346276 |
| 40 | 39 | 命中停顿 | 2399931799 | 2868182315 |
| 52 | 45 | 闪避 | 30132226 | 775879146 |

第 36 步仅关闭动态投影后 CRC32 为 432922959。第 39 步命中，40–46 步保留一次闪避请求和同一套 48 个矩阵值。第 47 步从该姿态开始混合。第 63 步返回待机，哈希 817164144。第 64 步结束哈希 1077270241。旧 480 步回放仍为 28441775，零掉步。

## 增量测试

在仓根复用已有 GUI 缓存。严格 VM 和 native 每种各 16 项。编辑过的弹反追击、回斩、终结和取消共 240 步，3 次通知、7 次命中，哈希 2075449825。

```powershell
. ./scripts/guard.ps1
$w=Get-Wang
$prior=$env:WANG_HOME
try {
    $env:WANG_HOME=(Resolve-Path ./examples/ChronoArena/build/wang-home).Path
    Invoke-BeProcess $w @('check','examples/ChronoArena/src/main.wang','--ownership') 60
    foreach ($file in 'packages/asset-library/tests/FbxRig','packages/asset-library/tests/ProceduralRig',
                       'examples/ChronoArena/tests/ArmTrial','examples/ChronoArena/tests/WeaponArm') {
        $a=@('test',"$file.test.wang",'--strict','-j','1','-v')
        Invoke-BeProcess $w $a 90
        Invoke-BeProcess $w ($a+'--native') 90
    }
} finally { $env:WANG_HOME=$prior }
```

此路径使用 FbxRig 采样器与程序化关节。窗口验证走合成键盘轨迹，手柄使用离线动作对照。实体输入、持续帧率及其他平台未验。后续[全身 GLB 玩家](FullBody.md)接入通用 Animator，并解决了当时记录的 94 条所有权诊断。
