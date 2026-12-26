# 策略地图订单示例

[Depot.tmj](Depot.tmj) 的规则图层定义墙、门、钥匙和撤离点。订单图层用带类型的点标记补给、钥匙与撤离目标。示例用 wang-tiled 读图，用 Dungeon2D 规划上下左右四个方向的路径并验证每步移动。两名单位共用只读地图，各自保留当前位置和门权限。

`Choose` 在同类可达订单中选移动步数最少的目标。步数相同以较小的对象 ID 优先。无可达目标时返回空路线。`Step` 每次只尝试一格，单位已偏离路线的上一格时拒绝该步。拿到钥匙后重新规划即可跨门。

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

本轮在 macOS arm64 使用 Wang Release `D8DD0DF14D20`。严格所有权检查通过 5 模块，VM 与 native 各通过 2 项。验证范围是地图、订单选择、各单位的门权限及确定性重演。多人避碰、存档、镜头和真实输入未验。

双单位存档尚未接入。复用 `src/business/Save.wang` 的原型在当前编译器下触发该模块 8 条既有所有权诊断，已撤除原型。后续恢复需要核对规则和订单图层，再用两个独立单位完整重演合法移动。

## 独立 AOT 与 VM 对照

[Main.wang](Main.wang) 读取同一张地图并运行完整的选单、取钥匙、撤离流程。它断言锁门时没有撤离路线，且载运单位收到侦察单位的旧路线时保持在格 11。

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

独立入口通过 5 模块严格所有权检查。在同一台 macOS 主机，用 pwsh 7.7 原生输出重定向捕获的 VM 和 AOT 标准输出逐字节一致，共 111 个 UTF-8 字节，含末尾换行。

```text
supply=20,40 blocked=-1 stale=rejected key=30 gate_cell=31 exit_order=10 exit_cell=16 steps=14 carrier_cell=11
```
