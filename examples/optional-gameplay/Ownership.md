# 四库严格检查与迁移

## 当前依赖

[wang.lock](wang.lock) 固定四个 Git 提交，并记录本地 Tween 依赖。按[本机复现](README.md#本机复现)准备缓存后，可在示例目录运行 `wang check src/main.wang --ownership` 和 `wang check tests/Reward.test.wang --ownership`。

| 依赖 | 提交或位置 |
| --- | --- |
| wang-json | `e0625eab` |
| BlackEngine-Camera2D | `311d4cda` |
| BlackEngine-Input | `f8906e67` |
| BlackEngine-Inventory | `c1228331` |
| BlackEngine-Tween | [引擎内的 Tween](../../packages/blackengine-tween/wang.toml) |

Tween 与其他三个库使用相同的 `wang-json` 分支和提交。将它单独换回旧的 Git 声明会带入另一份 `wjson` 锁，导致依赖冲突。

## 早期验证记录


2026-12-22 在 macOS arm64 使用同级 Wang release，编译器 SHA-256 为 `fb8343f68d1a7c92085274854b1aa102801a37c1d0320b291d6a7f54ffe73dde`。本次改动未发布。以下两组结果分开记账。

- [原锁](wang.lock) SHA-256 为 `65280f7c8fc330ec1210e7cdcff6405fc1a4e3422edba8e127ffe90ebcc155ff`。对 `src/main.wang` 运行默认 check 仍报告 11 条 E_BORROW_ESCAPE。下表列出来源。原锁的[配置交易](tests/ConfiguredReward.test.wang)在 VM 与 native 均通过 1 项。功能测试通过不能代替严格检查。
- 隔离候选使用同一份示例代码，在 guard 租约中复制各仓源码，只有临时清单改为本地 path。五个库入口、四个资源入口、领牌主入口和三个集成测试入口共 13 项严格检查通过。主入口共 7 个模块。单独检查库时会暴露额外只读写入问题，不能用组合入口代替。
- 组合测试 VM 与 native 各通过 6 项。配置加载、满包拒绝、腾位后短按、只领一次及 Tween 完成队列各有断言。固定回放每端 110 步，连续和稀疏表现采样保持一致。VM 和原生 AOT 主程序都输出 `reward=collected cards=2 from=240.0,120.0 mid=504.0,264.0 to=592.0,312.0`。

| 源项目 | 锁定提交前缀 | 组合逃逸 | 独立检查中该库自身原有诊断 | 候选入口文件 SHA-256 前缀 | VM / native 各通过 |
| --- | --- | ---: | ---: | --- | ---: |
| wang-json | 50bd0e5 | 6 | 47 | 3f97594d64c6 | 7 |
| BlackEngine-Input | 4e3bf01 | 1 | 52 | adcec8aedcd4 | 7 |
| BlackEngine-Inventory | 5a4514c | 3 | 72 | 7d0c16ad5085 | 7 |
| BlackEngine-Camera2D | b63a326 | 0 | 64 | 5dcd16714444 | 4 |
| BlackEngine-Tween | 9a3e597 | 1 | 36 | 59a4b94bef4f | 10 |

## 锁定版本与存档复验

本轮核对了公开的五个 `v0.1.0` 标签。指向的提交与 [wang.lock](wang.lock) 逐项一致。上述各提交都包含标题为 MIT License 的 `LICENSE`、带用法的 README 和 Wang 测试文件。这个核对仅覆盖五个锁定库。

使用 Wang Release `889B115949EF` 运行 [存档测试](tests/Checkpoint.test.wang)。原锁和隔离候选各通过 VM、native 的 3 项功能测试。原锁仍有 11 条已知所有权诊断。用候选从这三个测试函数生成临时独立入口，通过 10 个模块的严格检查。将同一入口分别在 VM 和原生 AOT 执行，三个断言用例结果一致。原有 Git 锁保持不变。

## 迁移边界

- Input 和 Inventory 的更新及消费直接通过所属对象和索引执行。FindState、FindItem、FindContainer、FindRecipe 改为独立快照，后续更新不再反映到旧返回值。要改状态调用对应模块的操作函数。帧内只需要数量或按键时，直接查询，避免反复复制槽位和配方。
- Camera2D 的位置、镜头跟随、缩放、震屏和配置写入移到相机实例内部。对外函数签名不变。
- JSON 的 Get、At 和 Pointer 返回所选子树快照，Push 和 Set 保存独立值。读取后修改子对象需显式写回。数组下标不再接受带前导零的多位数字或非数字。数组和对象副本有分配开销，尚未测量大配置开销。
- Tween 移除 AddListener 和 World.Listeners。调用方持有监听器并在推进时使用 UpdateWith、UpdateFixedWith 或 CompleteWith。只有当前调用会通知传入对象。多监听者由调用方组合。普通 Update、UpdateFixed、Complete 和完成队列仍可用。回调中终止并复用槽位不会把旧事件送给新句柄。

以上存在破坏性变更。正式升级需要先发布 JSON，再让四库引用经验证的新标签，最后更新消费端标签和锁，复验独立检查和组合。未修改已发布标签、项目锁或缓存源码。未验证 Windows、Linux、实体输入、帧耗时或分配次数。

## 复验命令

从 BlackEngine 根执行。先用 [README](README.md#本机复现) 所述原有缓存核查正式锁。首行 check 在旧版预期失败，请将后面的候选命令作为另一次操作执行。

```powershell
. ./scripts/guard.ps1
$w=Get-Wang
Push-Location ./examples/optional-gameplay
try {
    Invoke-BeProcess $w @('check','src/main.wang') 60
} finally { Pop-Location }
```

以下使用本地同级五仓，要求源码版本与上表对应。[Selection](tests/Selection.wang) 只处理隔离目录，原有 Git 选择测试仍要求原锁。若要单独复验库内测试，在相应临时库目录运行跟随仓库的测试。未调用 get、下载或安装。

```powershell
. ./scripts/guard.ps1
$w=Get-Wang
$root=$PWD.Path
$opt="$root/examples/optional-gameplay"
$pin=Get-BeSha256File "$opt/wang.lock"
$lease=New-BeRunCache
$homeBefore=$env:WANG_HOME
try {
    $scratch=$lease.FullName
    $env:WANG_HOME="$scratch/home"
    [void][IO.Directory]::CreateDirectory($env:WANG_HOME)
    $tree=@{wjson="wang-json";camera="BlackEngine-Camera2D";input="BlackEngine-Input";inventory="BlackEngine-Inventory";tween="BlackEngine-Tween"}
    foreach($id in $tree.Keys){
        $src="$root/../$($tree[$id])"
        [void][IO.Directory]::CreateDirectory("$scratch/$id")
        Copy-Item "$src/src","$src/tests","$src/wang.toml" -Recurse -Destination "$scratch/$id"
    }
    [void][IO.Directory]::CreateDirectory("$scratch/reward")
    Copy-Item "$opt/src","$opt/tests","$opt/wang.toml" -Recurse -Destination "$scratch/reward"
    Push-Location $root
    try {
        $relative=[IO.Path]::GetRelativePath($root,$scratch).Replace('\','/')
        Invoke-BeProcess $w @("run","examples/optional-gameplay/tests/Selection.wang","--",$relative,"none","candidate") 60
    } finally {Pop-Location}
    foreach ($id in 'wjson','input','inventory','camera','tween','reward') {
        $entry=if ($id -eq 'wjson') {'src/lib.wang'} elseif ($id -eq 'reward') {'src/main.wang'} else {'src/Lib.wang'}
        Push-Location "$scratch/$id"
        try {
            "$id $((Get-BeSha256File "$scratch/$id/$entry").Substring(0,12))"
            Invoke-BeProcess $w @('check',$entry,'--ownership') 60
            if ($id -ne 'wjson' -and $id -ne 'reward') { Invoke-BeProcess $w @('check','src/Resources.wang','--ownership') 60 }
        } finally { Pop-Location }
    }
    Push-Location "$scratch/reward"
    try {
        foreach ($name in 'ConfiguredReward','RewardReplay','Reward') {
            $entry="tests/$name.test.wang"
            Invoke-BeProcess $w @('check',$entry,'--ownership') 60
            $case=@('test',$entry,'--strict','-j','1','-v')
            Invoke-BeProcess $w $case 60 | Select-Object -Last 1
            Invoke-BeProcess $w ($case+'--native') 90 | Select-Object -Last 1
        }
        $vm=Invoke-BeProcess $w @('run','src/main.wang') 60
        $built=Invoke-BeBuildBin -Wang $w -Entry 'src/main.wang' -Root "$scratch/reward" -OutDir "$scratch/bin" -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 150
        $aot=Invoke-BeProcess $built.Exe.FullName @() 30
        if (($vm -join ' ') -cne ($aot -join ' ') -or ($aot -join ' ') -notmatch 'reward=collected cards=2') { throw "Different results: $vm / $aot" }
        "VM and AOT $aot"
    } finally { Pop-Location }
} finally {
    $env:WANG_HOME=$homeBefore
    Close-BeRunCache $lease
}
if ((Get-BeSha256File "$opt/wang.lock") -cne $pin) { throw 'Original lock changed' }
```

## 2026-12-23 二次隔离复验（Wang Release `889b1159`）

本轮在五个兄弟仓**未提交的本地候选工作树**上（HEAD 仍为各 `v0.1.0`，工作区源码修改时间为 12-23 02:43–02:45）重新复验。全程使用 `New-BeRunCache` 租约隔离复制源码，未修改兄弟仓文件、分支、标签或原 `wang.lock`。固化复验脚本：[`tools/verify-optional-candidates.ps1`](../../tools/verify-optional-candidates.ps1)（`-WithTests` 跑 VM/native 测试，`-StrictLibraryTests` 加跑全部库独立测试的 `--ownership`）。

编译器：Wang Release，SHA-256 `889b115949ef5a4de608bc3ad17c4f1a638fdf79fe5cf24c976093bc6e6c16ba`。原 `examples/optional-gameplay/wang.lock` SHA-256 前后保持不变。

| 源项目 | 候选入口文件 SHA-256 | 组合入口 `--ownership` | `src/Resources.wang` `--ownership` | 库独立测试文件 `--ownership` 0 错误 | 库测试文件 VM+native 全过 |
| --- | --- | --- | --- | --- | --- |
| wang-json | `97abad8220939380` | 通过 | — | 2 / 2 | 2 / 2 |
| BlackEngine-Input | `53c712055405ee4d` | 通过 | 通过 | 3 / 3 | 3 / 3 |
| BlackEngine-Inventory | `3efe3b564b786eeb` | 通过 | 通过 | 3 / 3 | 3 / 3 |
| BlackEngine-Camera2D | `43996fd52da98c17` | 通过 | 通过 | 3 / 3 | 3 / 3 |
| BlackEngine-Tween | `939a4f540965258d` | 通过 | 通过 | 3 / 3 | 3 / 3 |

- 组合 13 项严格检查（5 库入口 + 4 `Resources.wang` + reward `src/main.wang` + `ConfiguredReward` / `RewardReplay` / `Reward` 三个测试入口）全部通过 `--ownership`，原锁的 11 条组合逃逸在候选中清零。
- 与上一轮记录相比的重要变化：**五个库各自的全部 14 个 `tests/*.test.wang` 单独执行 `wang check --ownership` 也全部 0 错误**（旧表“独立检查中该库自身原有诊断”的 36–72 条已不再复现）。
- 三个领牌测试入口在候选中分别通过：VM `1/2/3` passed、native `1/2/3` passed。五个库的 14 个测试文件逐个以 `wang test --strict` 与 `--native` 执行，14/14 全部 VM 与 native 双端通过。
- VM 与 native AOT 主程序输出完全一致：`reward=collected cards=2 from=240.0,120.0 mid=504.0,264.0 to=592.0,312.0`（AOT 由 `Invoke-BeBuildBin` 原生构建并实跑）。
- 许可证与说明核对：五仓均含 `MIT` `LICENSE`、`README.md`、`README-CN.md` 与测试目录；候选含破坏性 API 语义（快照返回、无 `AddListener` 等，见上文迁移边界）。

仍未闭合项（因此主目标条目暂不勾选）：
1. 五个兄弟库的候选改动**尚未提交或发布**（工作树为 dirty，未打新标签）。正式切换 `examples/optional-gameplay/wang.lock` 需要单独发布授权后按 JSON → 四个库 → 消费端顺序发布新标签并更新锁，不能改写已发布的 `v0.1.0` 标签。
2. 原 Git 锁下组合 `check` 仍报原 11 条诊断（符合预期，候选未替换正式锁）。
3. 本轮未在 Windows/Linux 原生宿主复跑这组五库候选严格检查与测试，未做实体输入与帧耗时/分配测量。
