# 战后领牌

[本地源码候选和迁移说明](Ownership.md)记录 2026-12-22 的严格检查与配置测试。当前示例锁定的是四个可选库和 JSON 库的补丁版。下方保留原有 macOS 验收记录。

从 BlackEngine 根目录进入本示例即可单独构建。四个可选库都通过 Git 标签 `v0.1.1` 引入，`wang.lock` 同时锁定间接依赖 `wang-json`。复制示例时保留清单和锁文件。引擎根包、编辑器和默认模板均无新增依赖。

一次遭遇中，Input 将宿主传入的 Space 映射到 Collect。Inventory 检查牌组是否放得下两张 Comet，容量不足时保留全部奖励，腾出空间后需重新按键。领取成功时用 Camera2D 记录卡牌的屏幕起点，Tween 在 240 ms 内把牌从该起点移到牌组图标。飞行途中移动镜头或缩放时，卡牌沿同一条屏幕路径前进。输入按 16 ms 固定步推进，表现层使用独立的毫秒参数。示例在控制台输出坐标，未连接窗口、键盘或 GPU。

## 本机复现

在 PowerShell 7 中从 BlackEngine 根目录运行。首次准备需访问公开 Git 仓库。已有匹配的本机缓存时可跳过 `get`。

```powershell
. ./scripts/guard.ps1
$w = Get-Wang
Push-Location ./examples/optional-gameplay
try {
    Invoke-BeProcess $w @('get') 120
    Invoke-BeProcess $w @('run','src/main.wang') 30
    Invoke-BeProcess $w @('test','tests/Reward.test.wang','-j','1') 60
    Invoke-BeProcess $w @('test','tests/Reward.test.wang','-j','1','--native') 90
    Invoke-BeProcess $w @('build-bin','src/main.wang','--backend','native','--no-plugins','-o','build/reward') 120
    $exe = 'card-reward'
    if ($IsWindows) { $exe += '.exe' }
    Invoke-BeProcess (Join-Path $PWD "build/reward/$exe") @() 30
} finally {
    Pop-Location
}
```

macOS 上 VM 和 native 各通过 3 个用例，覆盖单次领取、容量不足后重试、移镜与动画端点。VM 和 AOT 程序均输出

```text
reward=collected cards=2 from=240.0,120.0 mid=504.0,264.0 to=592.0,312.0
```

## 四库独立增删

[Selection.wang](tests/Selection.wang) 从当前清单和[单库测试](tests/modules)生成一个临时测试入口。每轮移除一条 Git 依赖和对应测试，运行其余三项。然后在同一临时项目加回该库，复测加回的功能。两步都用原锁作起点，普通 `get` 重新解析，逐条比对仓库、标签和提交。少一个直接依赖时应剩 4 条锁记录，恢复后为 5 条，其中均包含共享的 `wang-json`。测试入口独立于依赖四库的战后领牌程序。

从 BlackEngine 根目录执行。需要已准备好上面的 Git 包缓存。命令仅覆盖受管临时目录内的清单与锁。严格检查失败会逐项输出诊断，运行完所有组合后返回失败。

```powershell
. ./scripts/guard.ps1
$w = Get-Wang
$sample = 'examples/optional-gameplay'
$tool = "$sample/tests/Selection.wang"
Invoke-BeProcess $w @('check',$tool) 30
$failed = @()
foreach ($removed in 'camera','input','inventory','tween') {
    $run = New-BeRunCache
    try {
        $dir = [IO.Path]::GetRelativePath($PWD.Path,$run.FullName).Replace('\','/')
        foreach ($omit in $removed,'none') {
            Copy-Item "$sample/wang.lock" -Destination $dir -Force
            $case = @('run',$tool,'--',$dir,$omit)
            Invoke-BeProcess $w ($case + 'stage') 30
            Invoke-BeProcess $w @('get',$dir) 30 | Select-Object -First 1
            Invoke-BeProcess $w ($case + 'verify') 30
            $suite = @('test',"$dir/Main.test.wang",'--strict','-j','1')
            if ($omit -eq 'none') {
                $suite += $removed.Substring(0,1).ToUpperInvariant() + $removed.Substring(1)
            }
            Invoke-BeProcess $w $suite 45 | Select-Object -Last 1
            Invoke-BeProcess $w ($suite + '--native') 60
            $log = "$dir/$omit.err"
            try { Invoke-BeProcess $w @('check',"$dir/Main.test.wang") 30 -ErrorFile $log }
            catch {
                $failed += "$removed/$omit"
                Write-Warning $_.Exception.Message
                Get-Content $log | Select-String '^error:| -->'
            }
        }
    } finally { Close-BeRunCache $run }
}
if ($failed.Count) { throw "Strict checks failed in $($failed -join ', ')" }
```

macOS arm64 上使用 Wang release CLI（SHA-256 前 12 位 `96AA75966902`）和原始 v0.1.0 锁。每行移除后 VM、native 各通过 3 项，加回后各通过 1 项。共 4 个不同用例，每种执行模式运行 16 次。

| 移除的依赖 | 加回后的复验 | 移除后严格诊断 | 恢复后严格诊断 |
| --- | --- | ---: | ---: |
| Camera2D | 缩放、无效缩放拒绝和坐标往返 | 11 | 11 |
| Input | 同一 tick 短按、单次消费和缓冲过期 | 10 | 11 |
| Inventory | 重量限制、容量预测和腾空后入包 | 8 | 11 |
| Tween | 暂停恢复、完成和过期句柄拒绝 | 10 | 11 |

## 多次领牌回放

在本例目录复用上面的 guard 和已锁定缓存。

```powershell
$suite = @('test','tests/RewardReplay.test.wang','--strict','-j','1')
Invoke-BeProcess $w $suite 60
Invoke-BeProcess $w ($suite + '--native') 90
Invoke-BeProcess $w @('check','tests/RewardReplay.test.wang') 60
```

2026-12-22 在 macOS arm64 上用 Wang release `D3AC8EA0178B` 复验。[回放](tests/RewardReplay.test.wang) 在 VM 和 native 各通过 2 项，每端 5 轮，每轮 22 个 16 ms 固定步。满包时重复按下失败，腾位后保持按住不会自动领取。编号 4 的步内按下再释放可以领取，后续短按不会重复奖励。逐步交易、数量、镜头缩放与缓动检查点在连续和稀疏显示采样下相同。最终 3 张牌落在 (592, 312)。输入由测试注入。

最后一条独立检查与 `src/main.wang` 仍报相同的 11 条所有权错误。定位在 Input 的 Lib.wang 第 61 行，Inventory 的 Lib.wang 第 55、65、75 行，Tween 的 Lib.wang 第 88 行，wang-json 的 lib.wang 第 69、73、292、300、350、368 行。锁文件未变。

### 飞行途中移动镜头

[飞行回归](tests/RewardFlight.test.wang) 在 120 ms 采样时移动镜头并缩放到 200%。世界投影变为 (232, 132)，屏幕飞行仍保持 (504, 264)。恢复已领取存档后，首帧直接位于牌组落点 (592, 312)。

用 Wang Release `D8DD0DF14D20` 和原 Git 锁的本机缓存，在 VM、native 分别通过飞行 2 项、回放 2 项及配置 1 项。将此测试用于[隔离候选复验](Ownership.md#复验命令)时，11 个模块通过严格所有权检查，VM 和 native 各通过 2 项。临时独立探针在 VM 与 AOT 运行同样的两个断言用例并得到同一输出。

```text
flight=504,264 restored=592,312
```

## 存档后继续领牌

[Checkpoint](src/Checkpoint.wang) 按版本保存 Comet 数量和本次遭遇的领取状态。领牌后用完牌，存档为 `be.card-reward/1|0|1`，恢复到新遭遇后再次按 Space 仍返回 `claimed`。满包时存档可恢复为待领取，腾位后重新按键就能正常领取。错误版本、非法内容或锁定槽位会使恢复失败，原来的数量、领取状态和事件队列保持原值。

传递存档文本时用 `checkpoint.Encode(game)` 和 `checkpoint.Apply(game, text)`。在桌面宿主上可用 `checkpoint.Save(game)` 原子写入 Wang 文件系统根目录下的 `CardReward.save`，启动后用新的 `reward.New()` 实例调用 `checkpoint.Load(game)`。`Load` 最多接受 20 字节，返回 `loaded`、`missing`、`invalid` 或 `read_failed`。只有完整记录通过验证才修改当前遭遇。宿主负责重建输入与镜头。已领取的卡牌恢复后显示在牌组落点。

在本例目录使用本机缓存和 `Get-Wang` 的 Release 编译器。

```powershell
$suite = @('test','tests/Checkpoint.test.wang','--strict','-j','1')
Invoke-BeProcess $w $suite 60
Invoke-BeProcess $w ($suite + '--native') 75
```

macOS arm64 使用 Release `889B115949EF`，三项测试在 VM 和 native 各通过一次。组合入口的 11 条已知所有权诊断均来自原锁下的依赖。沿用[隔离候选命令](Ownership.md#复验命令)，把测试入口改为 `tests/Checkpoint.test.wang`，同级五库候选的 10 个模块通过严格所有权检查，VM 和 native 各通过三项。原锁未修改。

### 跨进程存档复验

在同一 Apple M4 上，[文件测试](tests/CheckpointFile.test.wang) 在 VM 和 native 各通过 1 项，覆盖缺档、错误版本、超长文件、无效 UTF-8，以及失败后保留 live 状态和文件原字节。另用原锁在两个空目录互换 VM 和 native AOT 的写入、恢复顺序。4 次进程退出均成功，两个存档都是 20 字节的 `be.card-reward/1|0|1`。文件测试和跨进程探针在隔离候选下分别通过 11 个模块的严格所有权检查。实体输入、Windows 和 Linux 宿主未验。

用 Wang Release `D8DD0DF14D20` 增量复验，在原锁下通过 VM 和 native 的文件用例，跨进程写入与恢复两种顺序均通过。文件入口的严格检查仍报告依赖的 11 条 `E_BORROW_ESCAPE`，原锁保持原样。

以下从 BlackEngine 根目录复现 VM 写档、native AOT 读档。命令使用当前 Release 和本机锁定缓存，存档与探针在同一受管临时目录。

```powershell
. ./scripts/guard.ps1
$w = Get-Wang
$root = (Resolve-Path ./examples/optional-gameplay).Path
$probe = Join-Path $root 'tests/CheckpointProcess.wang'
$run = New-BeRunCache
try {
    $bin = Invoke-BeBuildBin -Wang $w -Root $root -Entry 'tests/CheckpointProcess.wang' -OutDir "$($run.FullName)/bin" -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 110 -SlotWaitSeconds 30
    Push-Location $run.FullName
    try {
        Invoke-BeProcess $w @('run',$probe,'--','write') 45 -SlotWaitSeconds 30
        Invoke-BeProcess $bin.Exe.FullName @('resume') 30 -SlotWaitSeconds 30
    } finally { Pop-Location }
} finally { Close-BeRunCache $run }
```

## 已知限制

2026-12-22 再用同级 Wang release `FB8343F68D1A` 在原锁和本地缓存下执行 `Invoke-BeProcess $w @('check','src/main.wang') 60`，仍报下列 11 条。示例自身没有新增诊断。

领牌入口和恢复四库的测试入口均有 11 条 `E_BORROW_ESCAPE`。按来源分为 `wang-json` 的 4 条返回与 2 条容器存储，Inventory 的 3 条查找返回，Input 的 1 条状态返回，Tween 的 1 条监听器存储。Camera2D 自身无此诊断。测试工具 `tests/Selection.wang` 单独严格检查通过。未修改依赖缓存或关闭检查。Windows 和 Linux 未验证。
