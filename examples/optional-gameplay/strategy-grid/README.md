# 策略地图订单示例

[Depot.tmj](Depot.tmj) 的规则图层定义墙、门、钥匙和撤离点。订单图层用带类型的点标记补给、钥匙与撤离目标。示例用 wang-tiled 读图，用 Dungeon2D 规划上下左右四个方向的路径并验证每步移动。两名单位共用只读地图，各自保留当前位置和门权限。

`Choose` 在同类可达订单中选移动步数最少的目标。步数相同以较小的对象 ID 优先。无可达目标时返回空路线。`Step` 每次只尝试一格，单位已偏离路线的上一格时拒绝该步。订单记录规划时的地图身份，重载后的地块或订单标记等出现改动时，先重新规划再前进。拿到钥匙后重新规划即可跨门。

## 订单图层验收

订单 ID 必须为唯一的正整数。标记需有类型，并对齐可通行格的原点。`access` 和 `extract` 分别标在规则层的钥匙与出口处。正常加载发现无效订单时终止并打印诊断。对已经符合地图结构要求的 Tiled 文本，可以用 `InspectOrders` 预检订单，空字符串表示通过。

从仓库根目录使用进程守护运行[定向测试](OrdersMapValidation.test.wang)。当前 Wang Release `D8DD0DF14D20` 下，测试入口严格检查覆盖 5 模块，VM 和 native 各通过 3 项。原生 AOT 探针正常载入 5 个订单，遇到重复 ID 20 时拒绝载入。

```powershell
. ./scripts/guard.ps1
$w = Get-Wang
$test = 'examples/optional-gameplay/strategy-grid/OrdersMapValidation.test.wang'
Invoke-BeProcess $w @('check',$test,'--ownership') 40 -SlotWaitSeconds 30
Invoke-BeProcess $w @('test',$test,'--strict') 45 -SlotWaitSeconds 30
Invoke-BeProcess $w @('test',$test,'--strict','--native') 55 -SlotWaitSeconds 30
```

## 无窗口复验

在 BlackEngine 仓库根目录运行以下命令。读取 [Depot.tmj](Depot.tmj) 的测试先验证两名单位分别选择订单 20、40，再复验锁门、拿钥匙、撤离与重演。撤离单位走 14 步，到达格 16。另一名单位停在原地，仍无法穿门。

```powershell
. ./scripts/guard.ps1
$w = Get-Wang
$test = 'examples/optional-gameplay/strategy-grid/Orders.test.wang'
Invoke-BeProcess $w @('check',$test,'--ownership') 40 -SlotWaitSeconds 30
Invoke-BeProcess $w @('test',$test,'--strict') 45 -SlotWaitSeconds 30
Invoke-BeProcess $w @('test',$test,'--strict','--native') 55 -SlotWaitSeconds 30
```

本轮在 macOS arm64 使用 Wang Release `D8DD0DF14D20`。严格所有权检查通过 5 模块，VM 与 native 各通过 3 项。移动补给点后，旧订单 20 被拒绝，步数保持为零。重新规划选择订单 40，一步到格 11。重载相同地图字节时，按原订单到格 19。独立 VM 与 AOT 探针得出同一结果。多人避碰、窗口呈现和真实输入未验。

双单位存档尚未接入。复用 `src/business/Save.wang` 的原型在当前编译器下触发该模块 8 条既有所有权诊断，已撤除原型。后续恢复需要核对规则和订单图层，再用两个独立单位完整重演合法移动。

## 独立 AOT 与 VM 对照

[Main.wang](Main.wang) 读取同一张地图并运行完整的选单、取钥匙、撤离流程。它断言锁门时没有撤离路线，且载运单位收到侦察单位的旧路线时保持在格 11。路线步由检查点对象记录，入口退出前重演这份记录，核对两名单位的终点与步数。

```powershell
. ./scripts/guard.ps1
$w = Get-Wang
$main = 'examples/optional-gameplay/strategy-grid/Main.wang'
$case = New-BeRunCache
try {
    $vm = Invoke-BeProcess $w @('run',$main) 35 -SlotWaitSeconds 30
    $binary = Invoke-BeBuildBin -Wang $w -Root $PWD.Path -Entry $main -OutDir (Join-Path $case.FullName 'bin') -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 80 -SlotWaitSeconds 30 -RequireOwnership
    $aot = Invoke-BeProcess $binary.Exe.FullName @() 35 -SlotWaitSeconds 30
    if (($vm -join "`n") -cne ($aot -join "`n")) { throw 'VM and AOT summaries differ' }
    $aot
} finally {
    Close-BeRunCache $case
}
```

加入订单记录后，独立入口通过 7 模块严格所有权检查，VM 与原生 AOT 输出仍为同一行。

```text
supply=20,40 blocked=-1 stale=rejected key=30 gate_cell=31 exit_order=10 exit_cell=16 steps=14 carrier_cell=11
```

## 双单位检查点

[Checkpoint.wang](Checkpoint.wang) 复用 BlackEngine 的 `SaveEncode`／`SaveDecode`。地图身份取自完整 Tiled 源文件，覆盖规则图层与订单点。文件中的移动记录最多 512 步，大写控制侦察单位，小写控制载运单位。读取入口最多读 1024 字节。恢复时用两名新单位执行每一步，全部成功才替换两名现场单位及其记录。

用 `Run.Move` 记录直接移动，用 `Run.StepOrder` 执行并记录规划路线的下一格。只有成功执行的步才写入记录。新增回归在前往钥匙的第二步保存，恢复后两名单位分别在格 20、11。尝试重走过期步会原地拒绝并保留存档。继续原路线到钥匙后，原局和恢复局的存档字节一致。

[无窗口单测](Checkpoint.test.wang) 检查两名单位的位置、步数与钥匙权限。地块或订单点变动、校验失败、记录越界或后段出现非法移动都保留原状态。

另一项回归使用校验正确的轨迹，侦察单位已取钥匙，载运单位停在门前格 30。追加穿越格 31 的一步后，恢复失败，两名现场单位及存档字节保持不变。载运单位在另一个合法轨迹中先自行取钥匙，第 9 步到达格 31。当前 Release `D8DD0DF14D20` 的严格检查覆盖 7 模块。检查点套件在 VM 和 native 各通过 5 项。

```powershell
. ./scripts/guard.ps1
$w = Get-Wang
$test = 'examples/optional-gameplay/strategy-grid/Checkpoint.test.wang'
$case = 'RestoreRequiresTheCarrierToFindItsOwnKey'
Invoke-BeProcess $w @('test',$test,$case,'--strict') 45 -SlotWaitSeconds 30
Invoke-BeProcess $w @('test',$test,$case,'--strict','--native') 55 -SlotWaitSeconds 30
```

从 BlackEngine 仓库根目录运行以下命令。程序只向新路径写入，最后清理守护目录。

```powershell
. ./scripts/guard.ps1
$w = Get-Wang
$probe = 'examples/optional-gameplay/strategy-grid/CheckpointProcess.wang'
$case = New-BeRunCache
try {
    $vmSave = Join-Path $case.FullName 'vm.save'
    $aotSave = Join-Path $case.FullName 'aot.save'
    $binary = Invoke-BeBuildBin -Wang $w -Root $PWD.Path -Entry $probe -OutDir (Join-Path $case.FullName 'bin') -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 80 -SlotWaitSeconds 30 -RequireOwnership
    Invoke-BeProcess $w @('run',$probe,'--','write',$vmSave) 35 -SlotWaitSeconds 30
    Invoke-BeProcess $binary.Exe.FullName @('resume',$vmSave) 35 -SlotWaitSeconds 30
    Invoke-BeProcess $binary.Exe.FullName @('write',$aotSave) 35 -SlotWaitSeconds 30
    Invoke-BeProcess $w @('run',$probe,'--','resume',$aotSave) 35 -SlotWaitSeconds 30
    if ([Convert]::ToHexString([IO.File]::ReadAllBytes($vmSave)) -cne [Convert]::ToHexString([IO.File]::ReadAllBytes($aotSave))) {
        throw 'VM and AOT save bytes differ'
    }
} finally {
    Close-BeRunCache $case
}
```

检查点测试与进程入口的严格所有权检查各覆盖 7 个模块。四次独立运行得到同一现场状态。两份 `WANGSV1` 文件逐字节相同，各 149 字节。

```text
checkpoint scout=16:14:escaped carrier=11:1:locked
```

## 恢复后的镜头对照

[镜头测试](CameraCheckpoint.test.wang) 复用可选 Camera2D 跟随存档恢复后的侦察单位。镜头先经一个 16 ms 平滑步移到世界坐标 (64, 112)，再对准钥匙格中心 (80, 176)。切换到 640×360 视口及 125% 缩放后，出口投影到屏幕 (520, 20)，反投影仍回到出口格。载运单位留在格 11，撤离路线仍被锁门阻断，重编码后的存档字节保持一致。

从 BlackEngine 根目录运行以下命令，使用可选示例的原锁和已准备好的本机缓存。

```powershell
. ./scripts/guard.ps1
$w = Get-Wang
Push-Location ./examples/optional-gameplay
try {
    $test = 'strategy-grid/CameraCheckpoint.test.wang'
    Invoke-BeProcess $w @('test',$test,'--strict') 45 -SlotWaitSeconds 30
    Invoke-BeProcess $w @('test',$test,'--strict','--native') 50 -SlotWaitSeconds 30
} finally {
    Pop-Location
}
```

Wang Release `D8DD0DF14D20` 下，原锁的 VM 和 native 各通过 1 项。用隔离目录中的两个源码候选复验，Camera2D 入口 SHA-256 前缀为 `43996fd52da9`，wang-json 为 `97abad822093`。候选通过 11 模块严格所有权检查，VM 和 native 各通过 1 项，独立 VM 与 AOT 输出一致。仅验证离屏坐标、单位权限及存档数据。

```text
key_cell=47 carrier_cell=11 exit_screen=520,20 save=unchanged
```
