# SceneAssets 原生 GPU 释放验收

本机独立探针走 ChronoArena 的 Wang 原生窗口与 OpenGL 后端。普通玩家入口保持原样。使用仓内 Orbit 网格、六格道具图集、内置字形和窗口的 CoreText 字体。临时包只有 WAL1 和四个对象，共 292,754 字节。无需安装字体、联网或获取第三方素材。

## 持有与释放

1. [SceneAssets](scene-assets.md) 让 world 和 hud 各持一份共享纹理引用。world 独占 [Orbit VBO](../examples/ChronoArena/src/ResidentMesh.wang)。首个图元有 8,496 个展开顶点，法线与位置共 203,904 字节。VBO 上传后查询缓冲大小。这个读取器限定为样本的紧密排列、浮点三分量和 16 位索引，未支持通用 glTF 布局。
2. [SceneGpu](../examples/ChronoArena/src/SceneGpu.wang) 在最后一个引用释放时只把句柄放入待删队列。渲染使用场景当前有效的句柄。保持一个 Store、一个缓存和一个上下文，切换放在渲染线程，关闭窗口前排空队列。
3. [探针](../examples/ChronoArena/tests/SceneGpuProbe.wang) 在纹理批次打开时卸载 world，确认旧场景句柄失效且 Drain 拒绝删除。结束批次后才允许阻塞式 `glFinish`。这个释放帧在卸载前无读回或 present。后端检查 `glIsBuffer` 和 `glIsTexture`，删除后立即检查对象名失效，避免名称复用干扰。没有待删对象时不等待。
4. 用保留的 hud 重绘，并和完整场景的 424×280 区域逐像素比较。第三轮再用故意缺失的对象触发候选失败，回收已上传的临时 VBO，通过旧 hud 句柄重画并复验。最后一帧提交 UI 后卸载 hud，统一等待并删除三张纹理。

## 本机结果

2026-12-22，Apple M4，1280×720，32 位深度，锁定 wang-gui v0.4.0。字体准备器 VM 生成并解码验证 26 个内置字形。原生探针的 27 个模块通过严格所有权检查。

| 三次进入、卸载、再进入 | 实测结果 |
| --- | --- |
| 整帧 CRC32 | 每轮 2580523171 |
| 卸载世界后和回退后 HUD CRC32 | 均为 2216210492 |
| 网格、图标、内置字形、CoreText 非底色像素 | 30,687、17,496、1,900、2,038 |
| VBO 上传及删除 | 各 4 次，含回退 1 次 |
| 纹理上传及删除 | 各 9 次，三种纹理每轮各 1 次 |
| 完成等待 | 7 批，结束时引用、缓存和待删队列均为空 |

本机保留 `examples/ChronoArena/build/scene-gpu-ff2f9c9881.png`。GL 完成屏障证明此前提交的操作已完成。当前通用 GltfLoader 和 wang-gltf 的独立严格检查问题仍需分别处理。

## 有界非阻塞退役

M4 原生窗口报告 OpenGL 2.1 Metal - 91.7，支持 `GL_ARB_sync`。可选 [SceneFences](../examples/ChronoArena/src/SceneFences.wang) 使用锁定 GUI 的函数入口。在空缓存上调用 `EnableDeferred(view,16,3)`，失败时沿用阻塞式 `Drain`。只在同一个上下文、同一渲染线程操作。普通战斗入口未变。

- 在贴图批次关闭、网格绘制返回、GUI 顶点提交后调用 `Service`。它先用 `glClientWaitSync(sync,0,0)` 检查队首，只释放确认完成的连续前缀。随后为本次新增尾部插入 `glFenceSync` 并执行 `glFlush`。空闲帧也要服务尚未清空的队列。返回 true 仍可能有在途对象。
- [定长队列](../packages/asset-library/src/Retirement.wang) 最多持有指定批数。活动对象、候选对象、待删对象共同占用对象额度。达到上限时拒绝新上传，原场景可继续用。关闭绘制批次后重试服务，必要时显式 `Drain` 再重新加载。额度按 GL 对象计数，单个大纹理的字节预算要单独控制。
- `Service` 在上下文错误或绘制中拒绝执行。队满时保留未提交的尾部，可以稍后重试。信号提交或查询失败时 `batches.faulted` 保持为真，先用 `Drain` 等待所有提交完成再恢复。退出时先卸载场景、结束批次，再确认 `Drain` 成功，最后关闭窗口。

探针使用下列调用顺序。业务可选择在队满时延后下一次场景加载，避免立刻等待。每次服务前都要结束正在录制的绘制批次。

```wang
const cache=gpu.Create(view);
const deferred=cache.EnableDeferred(view,16,3);
const host=new gpu.Host {view:view,cache:cache};
// 将同一 host 用于 scene.Load 和 scene.Unload。
// 每帧在完成绘制提交后执行以下分支。
if (deferred) {
    if (!cache.Service(view)) { Assert(cache.Drain(view)); }
} else {
    Assert(cache.Drain(view));
}
// 所有场景卸载后，在 gui.shutdown 之前执行一次。
Assert(cache.Drain(view));
```

### 正确性

[队列测试](../packages/asset-library/tests/Retirement.test.wang) 在 VM 和 native 各通过 5 项。合成信号覆盖超时、乱序、回绕、队满、提交失败、部分完成后查询失败和重复清理。实际驱动未注入故障。

M4 探针严格检查通过 32 个模块。两种模式各跑三轮场景切换。整帧 CRC32 同为 2580523171，卸载和失败回退后 HUD 逐字节相同，CRC32 为 2216210492。非阻塞正确性路径观察到 6 次超时，7 个完成标记全部确认并各释放一次，无 `glFinish`。此处为有界验证，允许两次查询之间休眠 1 ms，独立计时路径不休眠。单独的 4 对象压力用例保留 1 个已提交和 3 个未提交对象，拒绝 2 次新上传，排空后重试成功。重入用例让同一路径的新旧纹理同时存在，旧标记完成后只删旧纹理，新纹理仍可绘制，退出后两次删除配平。

### HD 场景切换 CPU 帧时间

同一程序每组在一个窗口内做四段交替。A 为阻塞，B 为非阻塞。每段先热身 4 次，再记录 16 次，每种模式每组 32 次。每次重新读取、解码并上传同一组资源，绘制、卸载两个场景，处理退役并 present。整帧从上一次 present 返回到这一次返回。释放阶段包含卸载、服务队列或完成等待。读回、排序和日志在计时外。每段最后排空单独计时。单位为毫秒。

| 顺序 | 模式 | 整帧 P50 | P95 | P99 / 最长 | 释放 P50 | present P50 | 超 16.67 ms |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| ABBA | A | 12.197 | 14.214 | 15.012 | 1.270 | 0.483 | 0/32 |
| ABBA | B | 11.136 | 14.149 | 14.181 | 0.623 | 1.691 | 0/32 |
| BAAB | A | 9.429 | 12.836 | 137.229 | 0.990 | 0.322 | 1/32 |
| BAAB | B | 10.625 | 13.838 | 14.977 | 0.617 | 0.458 | 0/32 |

反向组两段 B 各提交 20 批，19 批由零超时查询确认，最后一批在退出时阻塞排空，分别用 0.872 和 0.814 ms。每段待删峰值 8 个对象、1 批，未触发队满。对应 A 两段各等待 20 次，退出各用 0.002 ms。各段检查上传和删除各 20 个 VBO、60 张纹理，退出时对象与标记数均为零。

两组释放阶段中位数均下降，present 中位数均上升。整帧 P95 在正反顺序下方向不同，保持阻塞默认。每组 P99 与最大值相同，所有样本均超过 8.33 ms。

反向组第一段 A 有一帧达到 137.229 ms。该段释放阶段最大 1.445 ms，present 最大 4.067 ms，因此慢帧至少 131.717 ms 在调用卸载之前。这里包括事件轮询、读盘、解码、上传、绘制提交及线程调度，现有计时无法继续归因。结果只覆盖本机短样本，未量化 GPU 执行时间、显示间隔、真实显存或统一内存回收量。长时运行、完整战斗角色、窗口重建和其他平台仍待验。

ABBA 在加入单独的同路径新旧纹理并存用例之前采集，BAAB 在加入该用例之后采集。用例不在计时区间内。两次使用同一套 [Block](../examples/ChronoArena/tests/SceneGpuProbe.wang) 和[分位数统计](../examples/ChronoArena/tests/SwitchTimes.wang)，每次的 A 与 B 都在同一个原生程序、同一个窗口内完成。

## 复验命令

在仓根用 pwsh 7.7+ 和已有 ChronoArena 锁定缓存运行。下面默认复验反向 BAAB。将 `--compare-reverse` 换为 `--compare` 跑 ABBA，传空参数数组 `@()` 只跑原阻塞读回。只保留首轮读回 PNG，其余临时文件随租约清理。

```powershell
$ErrorActionPreference='Stop'
. ./scripts/guard.ps1
. ./tools/resolve-gui.ps1
$root=$PWD.Path
$act="$root/examples/ChronoArena"
$w=Get-Wang
$oldHome=$env:WANG_HOME
try {
    $env:WANG_HOME="$act/build/wang-home"
    [void](Get-BeGuiRoot -Editor $act)
    $test="$root/packages/asset-library/tests/Retirement.test.wang"
    Invoke-BeProcess $w @('check',$test,'--ownership') 60
    Invoke-BeProcess $w @('test',$test,'--strict','-j','1') 60
    Invoke-BeProcess $w @('test',$test,'--strict','-j','1','--native') 90
    Invoke-BeProcess $w @('check',"$act/tests/PrepareSceneFont.wang",'--ownership') 60
    Invoke-BeProcess $w @('check',"$act/tests/SceneGpuProbe.wang",'--ownership') 60
    $lease=New-BeRunCache
    try {
        $dir=$lease.FullName
        $bank="$dir/bank"
        $game="$dir/player"
        foreach ($folder in "$bank/assets","$game/assets","$game/build") {
            [void][IO.Directory]::CreateDirectory($folder)
        }
        Copy-Item "$act/blackengine.project.json" $game
        Copy-Item "$root/assets/models/orbit.glb" "$bank/assets"
        Copy-Item "$root/packages/ui-presets/assets/art/items.png" "$bank/assets"
        Copy-Item "$act/tests/SceneCaption.asset" "$bank/assets/caption.asset"
        Push-Location "$bank/assets"
        try {
            Invoke-BeProcess $w @('run',"$act/tests/PrepareSceneFont.wang") 60
        } finally { Pop-Location }
        Set-Content "$bank/wang.toml" -Value '[package]','name = "residency"','version = "0.1.0"'
        Set-Content "$bank/wang.assets.json" '{"format":"wang.assets/1","groups":["world"]}'
        $rows=foreach ($file in 'orbit.glb','items.png','font.png','caption.asset') {
            [ordered]@{ id=[IO.Path]::GetFileNameWithoutExtension($file); file=$file; sha256=(Get-BeSha256File "$bank/assets/$file") }
        }
        Set-Content "$bank/assets/world.catalog.json" (ConvertTo-Json -InputObject $rows -Compress)
        & "$root/tools/asset-library.ps1" import $bank world $game
        $entry="$act/tests/SceneGpuProbe.wang"
        $built=Invoke-BeBuildBin -Wang $w -Entry $entry -Root $act -OutDir "$dir/bin" -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 150
        Push-Location $game
        try {
            Invoke-BeProcess $built.Exe.FullName @('--compare-reverse') 90
            $proof="$act/build/scene-gpu-"+(Get-BeSha256File "$game/build/scene-gpu.png").Substring(0,10)+'.png'
            if (!(Test-Path $proof)) { [IO.File]::Copy("$game/build/scene-gpu.png",$proof) }
            "proof=$proof"
        } finally { Pop-Location }
    } finally { Close-BeRunCache $lease }
} finally { $env:WANG_HOME=$oldHome }
```
