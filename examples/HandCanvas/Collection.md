# 恢复手牌与缩图验收

以下功能限定在 `--collection` 收藏模式。默认[对战桌](Duel.md)使用单独的棋子状态。

在牌桌按 **S** 将当前局存到 Wang 文件根的 `Starfall.save`，下次启动后按 **L** 恢复。默认从仓根运行时文件也在仓根。只有一个本地槽位。新一次主动保存覆盖旧记录。启动、读档、R 重发和退出都不会写盘。宽屏右侧或窄屏顶部显示结果。拖动、特写、特写关闭手势、失焦或窗口重排期间快捷键被阻止。长按只响应一次。

[记录格式](Collection.wang)按商店、背包、手牌的绘制顺序保存 15 个槽的物品 ID，另存选择的槽位、余额、已打出张数和交易次数。读取时先校验版本、内容摘要、规范数字、物品位置、唯一性和账目，通过后才用当前窗口的布局重建焦点。没有牌时焦点为 -1。拖动状态、动画时刻及临时消息不存档。[本地读写](SaveSlot.wang)使用原子替换。读取失败保留当前局与原文件。摘要用于发现意外损坏，未提供防作弊或云同步。

若窗口在处理鼠标释放前已丢失指针捕获，本次拖动取消。普通释放仍可结算，因为 AppKit 会在轮询释放事件时清除捕获。[无窗口回归](PointerLifecycle.test.wang)覆盖中断购买、随后重新拖动成功及重复释放。实体鼠标与窗口切换待验。

按 Esc 关闭特写后马上拖牌时，关闭动作的重复键会被吸收。松键再按 Esc 仍可取消新拖动。[无窗口回归](InspectionInput.test.wang)验证按住和松键时迟到的事件都不夺取新抓取，正常松手只打出一张牌。

## 原生对照

收藏页拖动期间，R 的短按与长按均不会重置牌桌。HD 原生探针保留 2 次操作、6 金币。v1 恢复时先逐项校验 15 个固定槽的顺序，交换 104 和 105 或尾随 NUL 均拒绝，当前进度与上一份有效存档保持可用。恢复失败后可再次按 Enter 读取修正后的内容。

2026-12-22，macOS Apple M4 OpenGL，Wang release `fb8343f68d1a`，GUI v0.4.0。测试在独立文件根中启动两个进程，使用 [AppKit 合成事件](SaveProbe.wang)调用实际窗口逻辑。第一个进程先验证缺档，再打出 105 槽的牌、把商品 302 拖到背包 204，用数字键盘 Enter 补到 105，按 S 后继续出牌。第二个进程仍从初始局开始。在特写和按住手牌时尝试 S 与 L 均无效。结束操作后按 L 恢复焦点 105、物品 2、3 金、已打出 1 张、3 次交易。再按 Enter 后有 4 金、已打出 2 张、4 次交易，存档文件保持原样。

| 原生客户区 | 保存和恢复的手牌区 CRC32 | 读档整帧 CRC32 | 0 至 1 秒动效变化像素 | 0 与 6 秒整帧 CRC32 |
| --- | ---: | ---: | ---: | ---: |
| 1280×720 | 3425183196 | 1024379648 | 20563 | 2244126598 |
| 3840×2160 | 1895302703 | 1616498896 | 187736 | 2550408602 |

两个尺寸分别在同一 1.2 秒相位比较保存与恢复的手牌区，排除不同的状态消息。两种尺寸的存档 SHA-256 都是 `66847f0944d7dd9d6b55bb68284195e8cc1d3bcb427c4d9a077c4bcc3a07cc61`，继续出牌后的记录摘要都为 `e8952cd0c3a6b1771ba48d81447793e157deecf4df37f025bf37795a9f0fc208`。动效与循环用初始牌桌单独检查，八张牌的外露区域均有变化，区域外变化为零。

## 缩图取样

[材质](src/Portrait.wang)按一个目标像素在 625×625 原画上覆盖的面积加权，把两个相邻样本合为一次硬件线性采样。商店、背包、焦点预览和手牌共用这条缩小路径。手牌动效在底图取样后添加。放大特写仍使用原插值。缩小比超过 7 时使用固定 4×4 近似，该极小尺寸尚未实测。

[缩图探针](ThumbnailProbe.wang)逐幅读回无动效的 1:1 原图，独立用整数交叠面积计算每个目标像素的 RGB 参考值。下表为每通道绝对误差均值，范围 0–255，越低越接近参考。四幅图都必须单独改善。

| 画面 | HD 130 px 旧线性 | HD 面积 | 4K 394 px 旧线性 | 4K 面积 |
| --- | ---: | ---: | ---: | ---: |
| EMBER | 11.0104 | 0.2501 | 2.3925 | 0.2516 |
| TIDE | 12.3528 | 0.2505 | 2.5980 | 0.2518 |
| ECLIPSE | 10.0250 | 0.2512 | 2.1809 | 0.2517 |
| SOLAR | 12.0239 | 0.2510 | 2.5724 | 0.2516 |

这里测量缩小保真度。源图仍为 625×625。未测滤镜的帧时间成本、物理 4K 显示器完整可见性、实体键鼠、触控和其他宿主。

## 复验

从仓根运行，使用 [已验证的 GUI 缓存](README.md#运行)。下述命令只在受管目录中写测试存档。输出 PNG 到示例的 build 目录，若已有不同内容则停止。测试退出后不保留测试局。

```powershell
. ./scripts/guard.ps1
$w=Get-Wang
$demo=(Resolve-Path ./examples/HandCanvas).Path
. ./tools/resolve-gui.ps1
if ($env:WANG_SANDBOX) { throw 'Use a new file root for the probe' }
$prior=$env:WANG_HOME
$lease=New-BeRunCache
try {
    $cache=Join-Path $PWD 'examples/ChronoArena/build/wang-home'
    if (Test-Path "$cache/.verified") { $env:WANG_HOME=$cache }
    [void](Get-BeGuiRoot -Editor $demo)
    $dir=$lease.FullName
    $flags=@('--backend','native','--no-plugins')
    $built=Invoke-BeBuildBin -Wang $w -Entry 'SaveProbe.wang' -Root $demo -OutDir "$dir/probe" -ExtraArgs $flags -TimeoutSeconds 180
    $exe=$built.Exe.FullName
    [void][IO.Directory]::CreateDirectory("$demo/build")
    foreach ($size in @('HD','4K')) {
        $stage="$dir/$size"
        [void][IO.Directory]::CreateDirectory("$stage/examples/card-lighting")
        [void][IO.Directory]::CreateDirectory("$stage/build")
        [IO.File]::WriteAllText("$stage/.hand-save-probe","isolated")
        Copy-Item "$demo/../card-lighting/starfall.png" "$stage/examples/card-lighting"
        Push-Location $stage
        try {
            $flag='--'+$size.ToLowerInvariant()
            Invoke-BeProcess $exe @('--save',$flag) 45
            $saved=Get-BeSha256File "$stage/Starfall.save"
            Invoke-BeProcess $exe @('--resume',$flag) 70
            if ($saved -cne (Get-BeSha256File "$stage/Starfall.save")) { throw 'Changed save' }
            $target="$demo/build/HandSave-$size.png"
            if (!(Test-Path $target)) { Copy-Item build/Restored.png $target }
            if ((Get-BeSha256File $target) -cne (Get-BeSha256File "$stage/build/Restored.png")) { throw 'Different existing screenshot' }
        } finally { Pop-Location }
    }
    foreach ($name in 'ThumbnailProbe','InspectionProbe') {
        $test=Invoke-BeBuildBin -Wang $w -Entry "$name.wang" -Root $demo -OutDir "$dir/$name" -ExtraArgs $flags -TimeoutSeconds 180
        $cases=if ($name -eq 'ThumbnailProbe') { '--hd','--4k' } else { '--hand','--hand-4k' }
        Push-Location "$dir/HD"
        try {
            foreach ($arg in $cases) { Invoke-BeProcess $test.Exe.FullName @($arg) 90 }
        } finally { Pop-Location }
    }
} finally {
    $env:WANG_HOME=$prior
    Close-BeRunCache $lease
}
```

常规玩家、SaveProbe、ThumbnailProbe 与 InspectionProbe 均通过严格检查和原生构建。图形测试仍从探针启动。规则测试沿用 [README](README.md#运行) 中的 guard 命令，限定 Collection、SaveSlot、SaveKeys、EventSystem 和 InspectionInput。VM 与 native 分别通过 7、1、4、7、8 项，共 27 项。
