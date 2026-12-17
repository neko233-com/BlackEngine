# 世界分块调度

[world_stream.wang](../src/scene/world_stream.wang) 按相机所在的 XZ 网格选择分块，控制场景中的预制体实例。每次调用推进一个固定 tick。调度器不读墙钟，`stream_tick` 的 `dt` 参数只保留接口兼容性。

## 接入

1. 用 `stream_config_new(chunk_size, radius)` 和 `stream_new(cfg, scene, manager)` 创建流。默认选择边长为 `2 × radius + 1` 的正方形。用 `stream_config_ring(cfg, inner)` 改为按欧氏距离计算的闭圆环。
2. 将已解析的预制体传给 `stream_source_set_sized(ws, path, prefab, bytes)`，再调用 `stream_bind(ws, chunk_id(cx, cy), path)`。同一路径可供多个分块实例使用。成功发布返回从 1 开始的版本号，空白路径或非正字节数返回 0。
3. 固定步长回放调用 `stream_tick_grid(ws, cx, cy)`。使用世界坐标可调用 `stream_tick(ws, center, dt)`，其中 X 和 Z 除以块边长后向下取整。两种入口都返回 `StreamTick`。
4. 重新发布同一路径会标记已加载实例为脏。替换通过 [prefab_apply](../src/scene/prefab.wang) 对账，保留能匹配的实体 ID。卸载时移除实例并释放其资产句柄。

坐标范围是每轴 ±1,000,000,000，边界处裁掉越界邻块。半径为 0 至 32，内半径为 0 至外半径，块边长大于 0 且不超过 10¹⁵。配置非法时 `error` 非空，`rejected=1`，帧号保持不变。

## 预算与执行顺序

| 配置 | 默认值 | 作用 |
|---|---:|---|
| `max_resident_chunks` | 256 | 同时驻留的块数 |
| `max_resident_bytes` | 256 MiB | 驻留实例的逻辑字节总量 |
| `max_queue` | 32 | 等待加载的请求数 |
| `max_loads`、`max_unloads`、`max_applies` | 各 4 | 每 tick 分别可完成的加载、卸载、热更新次数 |
| `max_load_bytes`、`max_unload_bytes` | 各 32 MiB | 每 tick 可推进的入站、出站逻辑字节数 |
| `evict_delay` | 1 | 离开目标集合后保留的额外 tick 数 |

每个 tick 按距离平方、`cx`、`cy` 升序重建请求队列。传送后过期任务立即让位。先按相反顺序释放超过保留期的块，再处理加载，最后处理热更新。保留期内重新进入目标集合可复用原实例。卸载尚未完成时返回，也会取消这次卸载。

单块可以跨多个 tick 累计传输进度。将某方向字节预算设为 0 会暂停该方向，恢复正值后继续。热更新同时使用新版本的加载额度和旧版本的卸载额度，任一方向暂停都会暂停替换。进度完成时才一次性修改场景。取消加载或更换资源版本会清除失效进度。调低常驻预算后，已有实例受保留期和卸载吞吐约束，实际常驻量可能暂时高于新上限。

## 观测与边界

| 观察项 | 解释与排查 |
|---|---|
| `resident_chunks`、`resident_bytes` | tick 结束时仍驻留的块数和逻辑字节。分块在卸载完成前继续占用额度。 |
| `load_bytes`、`unload_bytes` | 本次实际扣除的逻辑额度，包括尚未完成的工作。用 `loads`、`unloads`、`applies` 查看完成数。 |
| `waiting` | 视野中已绑定但尚未发布的路径。新块处于 `waiting`，不占队列。仍在目标集合中的已加载块继续显示旧实例，直到可替换。 |
| `queued`、`cancelled`、`dropped` | 分别为剩余队列长度、上次排队但本次未保留的请求数、因队列已满未入队的请求数。后续 tick 会重新选择。 |
| `blocked` | 常驻容量、吞吐或次数不足导致的等待次数，包含排队中的请求。同一块可以连续多次计数。 |
| `rejected` | 先检查 `error`。若为空，查看单块成本是否超过常驻字节上限。可缩小预制体或提高上限。 |

**计费范围**按每个实例计算。旧入口 `stream_source_set` 估算 64 字节基础成本、每个展开实体 192 字节和网格数组每元素 8 字节。清单可通过 `stream_source_set_sized` 指定更合适的成本。进程 RSS、GPU 显存、临时分配、资源目录及共享缓存均需另行测量。

**稀疏范围**只为进入队列或显式绑定的坐标建立记录。未绑定块按 64 字节空模板处理，卸载后其记录保留至下一次调度。显式绑定和已发布源会持续保留，沿途不断注册新路径会扩大目录。当前使用线性查找，目录规模会影响调度耗时。

**I/O 范围**由调用方准备预制体。[资产管理器](../src/assets/manager.wang) 记录路径、模拟读取和引用计数。调度器没有异步读盘、解压或 GPU 上传管线。字节进度用于控制提交时机，无法限制一次实例化的 CPU 耗时。

## 验收

在仓库根目录使用 PowerShell 7.7+。可通过 `WANG_EXE` 指定本地编译器。所有编译、测试和原生程序都使用仓库守护器，构建产物放入带归属标记的临时目录。

```powershell
#requires -Version 7.7
$ErrorActionPreference = 'Stop'
. ./scripts/guard.ps1
$wang = Get-Wang
Invoke-BeProcess $wang @('test','tests/world_stream.test.wang','--strict') 120
Invoke-BeProcess $wang @('test','tests/world_stream.test.wang','--strict','--native') 120
$run = New-BeRunCache
try {
    $bin = Join-Path $run.FullName 'bin'
    Invoke-BeProcess $wang @(
        'build-bin','src/tools/world_stress.wang','--backend','native','--no-plugins','-o',$bin
    ) 300
    $exe = @(Get-ChildItem -LiteralPath $bin -File -Filter '*.exe')
    if ($exe.Count -ne 1) { throw 'Expected one native stress executable' }
    Invoke-BeProcess -FilePath $exe[0].FullName -TimeoutSeconds 120
} finally {
    Close-BeRunCache $run
}
```

[压力入口](../src/tools/world_stress.wang) 在空白网格上反复跨界并跳转远处，独立运行两轮，每轮 4096 tick。程序逐 tick 断言常驻不超过 6 块及 384 字节、队列不超过 4 项、双向吞吐各不超过 128 字节、记录数不超过 12，并要求两轮摘要完全一致。

该路线的实测基线为 `ticks=4096 peak_records=10 blocked=22013 checksum=127038620`。这里的峰值统计网格记录数，校验值覆盖调度计数和队列坐标。该结果仅验证这条合成路线的确定性和有界性，真实项目还需单独测试资产读取、场景实体数、帧时间及内存峰值。
