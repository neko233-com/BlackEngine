# 跨场景资源释放

原生 OpenGL 网格、图集、UI 字体和 GPU 完成后释放见[本机设备验收](scene-gpu.md)。本页单独记录通用持有语义与 CPU 缓存。

[SceneAssets.wang](../packages/asset-library/src/SceneAssets.wang) 让多个场景共用同一个宿主缓存。它接收 [Library](asset-library.md) 已读好的 WAL1 组和需要的目录 ID。GUID 在导入时解析。切换只改变内存中的持有关系，磁盘对象和发布索引保留。

## 接入

参考 [可运行的 PNG 与 WAV 宿主](../packages/asset-library/examples/SceneReadback.wang) 和 [接口](interface-lock.md#2026-12-22-跨场景资源释放)。以下片段中 `map`、`bag` 已成功载入，`cache` 实现 `scene.Host`。每个 Store 始终使用同一个缓存，所有操作在同一线程串行执行。

```wang
const s = scene.Create();
Assert(scene.Load(s,"main",map,["terrain","select"],cache));
const sound = scene.Handle(s,"main","select");
if (!scene.Load(s,"main",bag,["items","select"],cache)) {
    Io.Println(scene.LastError(s));
    // 当前仍是地图，可以再次尝试。
}
AssertEq(scene.Handle(s,"main","select"),sound);
Assert(scene.Unload(s,"main",cache));
```

- 同名加载替换当前场景。使用另一个名字（如 `hud`）可叠加一组持续存在的资源。每次成功进入一个新名字，退出时要显式卸载一次。不要在每帧重复加载。
- 同一 ID 的内容更新后，主场景可以使用新版本，预览场景仍可持有旧版本。只有最后一个使用旧版本的场景退出时，旧句柄才失效。
- 先检查所有 ID，再按输入顺序对新路径调用 `Acquire`。空场景名、空列表、重复或未知 ID 均被拒绝。不同 ID 可以指向同一对象。场景按完整路径各持有一次，须保持项目根写法一致。索引清空或重读不改变已提交的路径。
- `Acquire` 返回 false 前由宿主清理该次局部数据，Store 逆序释放本次已成功取得的新对象。原场景保持可读。提交时先持有新资源，再撤下旧引用。最后一次引用消失时，旧句柄失效，宿主收到一次 `Release`。再次进入分配新句柄。句柄仅在所属 Store 内有效，不写入存档。
- 回调可查询已提交的场景，嵌套加载和卸载会返回 false。宿主应保证释放可执行。使用 GPU 时应交由宿主在相关命令完成后销毁资源。切换期间须预留新旧场景同时驻留的空间。

## 小样本复验

在仓根用 pwsh 7.7+ 运行。只借用 ChronoArena 的项目清单供导入器识别目标目录。两个组来自仓内 UI 预设，临时工程随租约关闭清理。

```powershell
$ErrorActionPreference='Stop'
. ./scripts/guard.ps1
$root=$PWD.Path
$lib="$root/packages/asset-library"
$wang=Get-Wang
Push-Location $lib
try {
    foreach ($file in 'src/SceneAssets.wang','tests/SceneAssets.test.wang','examples/SceneReadback.wang') {
        Invoke-BeProcess $wang @('check',$file,'--ownership') 45
    }
    Invoke-BeProcess $wang @('test','tests/SceneAssets.test.wang','--strict','-j','1') 75
    Invoke-BeProcess $wang @('test','tests/SceneAssets.test.wang','--strict','-j','1','--native') 75
} finally { Pop-Location }
$run=New-BeRunCache
try {
    $game=Join-Path $run.FullName 'scene data'
    $bin=Join-Path $run.FullName 'bin'
    [void][IO.Directory]::CreateDirectory("$game/assets")
    Copy-Item "$root/examples/ChronoArena/blackengine.project.json" $game
    foreach ($group in 'minimap','inventory') {
        & "$root/tools/asset-library.ps1" import "$root/packages/ui-presets" $group $game
    }
    Push-Location $lib
    try {
        $null=Invoke-BeBuildBin -Wang $wang -Entry 'examples/SceneReadback.wang' -OutDir $bin -Root $lib -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 120
    } finally { Pop-Location }
    Push-Location $game
    try {
        $exe=Get-BeExecutableName 'blackengine-asset-library'
        $vm=Invoke-BeProcess $wang @('run',"$lib/examples/SceneReadback.wang",'--','.') 60
        "VM $vm"
        $aot=Invoke-BeProcess "$bin/$exe" @('.') 60
        "AOT $aot"
        if ($vm -cne $aot -or $vm -notmatch 'Scene readback PASS') { throw 'Scene readback mismatch' }
    } finally { Pop-Location }
} finally { Close-BeRunCache $run }
```

2026-12-22，macOS arm64，Wang release SHA-256 前缀 `fb8343f68d1a`。三个入口严格所有权检查通过。[场景测试](../packages/asset-library/tests/SceneAssets.test.wang) 在 VM 和 native 各通过 6 项。首次获取失败未留下场景，同摘要文件在不同项目根独立持有。记录回调的用例中，16 次交替替换后两个对象仍存活，最终获取和释放各 18 次。GLB 路径和字体图集别名只验证持有语义。

真实读回在 VM 与原生 AOT 得到相同结果。

| 操作 | 缓存持有字节 | 观察 |
| --- | ---: | --- |
| 进入地图 | 212,351 | terrain PNG 与 7,680 帧 PCM WAV |
| 预加载 items 后第三个对象缺失 | 212,351 | 新 PNG 回收，旧地图与音效句柄保持 |
| 重试进入背包 | 25,864 | items PNG 与原 WAV |
| 返回地图 | 212,351 | terrain 取得新句柄，旧句柄仍失效 |
| 卸载 | 0 | 5 次成功读取、1 次缺失、5 次释放，WAV 只读 1 次 |

切换峰值 222,811 字节。只计算示例缓存保存的原始文件长度。PNG 验签名，WAV 检查格式、采样率和帧数。未测完整纹理解码、字体加载、进程常驻内存、GPU 资源退役、Windows 或 Linux。
