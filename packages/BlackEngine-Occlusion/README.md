# BlackEngine Occlusion

[Occlusion.wang](src/Occlusion.wang) 根据硬件样本查询决定某个物体是否可以暂时跳过昂贵绘制。适合深度遮挡体稳定且能提供保守代理几何的场景。只要结果仍不确定就绘制物体。遮挡判断不影响碰撞和战斗模拟。

## 每帧调用顺序

1. `occlusion.New(capacity)` 创建一个视图的可见性记录。检查 `ok` 和 `error`。每个代理占独立槽，容量 1 到 4096。设备实现 `Queries` 的 `Samples`、`Begin` 和 `End`。
2. 先画确定的遮挡体，再调用 `Frame(frame,viewRevision)`。帧号从非负数严格递增。切镜头、改变视口、投影、遮挡体或深度生成方式时增加视图版本。物体或代理变化时增加该槽的 `objectRevision`。
3. 调用 `Visible(gpu,slot,objectRevision,eligible)`，保存是否需要实际绘制。包围范围不可信或与近裁剪面相交时传 false。只有上帧的查询与两个版本均匹配、且连续两次取得零样本，才允许跳过。
4. 即使本帧决定跳过，仍尝试 `BeginBounds(gpu,slot)`。返回 true 后绘制覆盖整个物体的代理，并配对调用 `EndBounds(gpu)`。再按保存的结果绘制真实材质。若设备出错，报告错误并按可见处理。

`Samples` 返回非负样本数、-1 表示等待中、小于 -1 表示失败。等待时不覆盖未完成的查询。跳帧、过期、版本变化和正样本都会清除连续零样本计数。设备读取失败会停用相应槽并记录错误。`tested`、`accepted`、`pending`、`issued` 和 `culled` 由每次 `Frame` 重置。

## OpenGL 适配与验收

可单独导入 [OcclusionGL.wang](src/OcclusionGL.wang)，通过 `Open(loader,capacity)` 创建设备，检查 `ready` 和 `error`。适配器使用兼容上下文中的 `GL_SAMPLES_PASSED`。先查询结果是否可用，再读取样本数。绘制代理时关闭颜色和深度写入，启用深度测试，完成后恢复状态。宿主需保证遮挡深度有效、无嵌套查询，并在销毁上下文前调用 `Dispose()`。统计的是样本数及请求状态，不能据此得到 GPU 时间。

[Tidal Garden 的绘制路径](../../examples/TidalGarden/src/Draw.wang)先写入静态岩架深度，再测两个贝壳代理。两者互不作为遮挡体。macOS M4 上的 [1920×1080 原生离屏对照](../../examples/TidalGarden/README.md)中，切换视角的第一帧接受旧结果 0 个，两个物体都绘制。初始视角和切换后的图像分别与同视角完整绘制逐像素一致。整组累计跳过 10 次贝壳材质绘制，仍需代理绘制。未据此推断帧时间收益。

## 复验

在 BlackEngine 仓根用 pwsh 7.7 运行无窗口测试。

```powershell
. ./scripts/guard.ps1
$w = Get-Wang
Push-Location ./packages/BlackEngine-Occlusion
try {
    foreach ($name in @('Visibility','GpuApi')) {
        $t = "tests/$name.test.wang"
        Invoke-BeProcess $w @('check',$t,'--ownership') 75 -SlotWaitSeconds 30
        Invoke-BeProcess $w @('test',$t,'--strict') 90 -SlotWaitSeconds 30
        Invoke-BeProcess $w @('test',$t,'--strict','--native') 120 -SlotWaitSeconds 30
    }
} finally { Pop-Location }
```

macOS M4，Wang Release `DDB5D058…E77829F`。两个文件严格所有权检查通过。VM 和 native 各通过 4 项，其中 3 项验证可见性时序、等待及故障，1 项验证缺失图形后端时显式报错并保留绘制。
