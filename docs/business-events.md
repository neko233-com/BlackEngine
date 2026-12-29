# 可选业务事件

[Events.wang](../src/business/Events.wang) 提供单线程同步路由。频道 ID 可由业务消息类型或界面动作映射，发布路径只访问目标频道。应用根据路由 ID 调用普通 Wang 函数，业务状态仍由调用方持有。

## 发布示例

以下片段放在 `src/tools/` 下可使用同样的相对导入。频道 0 对应到账事件，两个路由分别更新余额和显示消息。

```wang
import "../business/Events.wang" as events;
@Version("1")

fn main() {
    const b=events.Bus(16,128,4);
    Assert(events.Subscribe(b,0,5,10)>0);
    Assert(events.Subscribe(b,0,9,11)>0);
    const ticket=events.Publish(b,0,25,"Income");
    Assert(ticket>0);
    var balance:int64=0;
    while (events.Next(b,ticket)) {
        const call=events.Current(b);
        var code:int64=0;
        if (call.route==10) {balance+=call.value;}
        else if (call.route==11) {Io.Println(call.text);}
        else {code=404;}
        events.Report(b,ticket,code);
    }
    AssertEq(events.Finish(b,ticket),2);
    AssertEq(balance,25);
    events.RemoveOwner(b,9);
    events.Dispose(b);
}
```

- `Bus(channels, capacity, depth)` 预分配频道、订阅槽和每层快照。频道从 0 开始，最多 65536 个。最多 65535 个订阅、64 层嵌套，`capacity × depth` 不超过 131072。参数非法时 `closed=true`。大文本由调用方控制大小。
- 订阅者 `owner` 和路由 `route` 为正整数。允许重复订阅，每次返回独立的代际句柄。句柄只在所属总线内使用。用 `Unsubscribe` 撤销一个句柄，`RemoveOwner` 按拥有者分桶撤销，`ClearChannel` 清空一个频道。分桶冲突会增加查找开销。
- `Subscribe` 和 `Publish` 失败返回 0 并增加 `rejected`。发布按订阅顺序复制目标频道的路由数据，开销随该频道的监听数增长。后续退订、清空或复用槽位会影响新发布，包括嵌套发布。外层快照继续原顺序，业务对象需存活至本轮派发完成。
- 按后进先出顺序完成嵌套派发。仅在 `Next` 成功后读取 `Current`，不要修改或长期保存这个复用对象。每次调用 `Report` 上报 0 表示成功，非零表示业务失败。遗漏上报按 -1 记录。失败不阻断后续路由，但模块无法捕获 `Panic` 或恢复进程错误。
- `Finish` 返回成功派发次数，提前结束或票据无效返回 -1。观察 `delivered`、`failed`、`last_error`、`last_handle`、`last_owner` 和 `last_route`。最终 `Dispose` 会使所有活动票据和句柄失效。

## 验收与基准

在仓库根目录使用 PowerShell 7.7+。解释器与原生各通过 6 个用例。以下为一次本机原生基准结果，每次派发 8 个路由。计时排除初始化与订阅，耗时受机器负载影响，两组的 4 毫秒差异不足以判定性能提升。

| 无关订阅 | 发布次数 | 成功派发 | 校验值 | 耗时 |
|---|---:|---:|---:|---:|
| 0 | 100000 | 800000 | 40003200000 | 123 ms |
| 8192 | 100000 | 800000 | 40003200000 | 119 ms |

```powershell
#requires -Version 7.7
$ErrorActionPreference = 'Stop'
. ./scripts/guard.ps1
$wang = Get-Wang
Invoke-BeProcess $wang @('test','tests/BusinessEvents.test.wang','--strict') 120
Invoke-BeProcess $wang @('test','tests/BusinessEvents.test.wang','--strict','--native') 120
$run = New-BeRunCache
try {
    $bin = Join-Path $run.FullName 'bin'
    Invoke-BeProcess $wang @(
        'build-bin','src/tools/EventsBench.wang','--backend','native','--no-plugins','-o',$bin
    ) 300
    $exe = @(Get-ChildItem -LiteralPath $bin -File -Filter '*.exe')
    if ($exe.Count -ne 1) { throw 'Expected one benchmark executable' }
    Invoke-BeProcess -FilePath $exe[0].FullName -TimeoutSeconds 120
} finally {
    Close-BeRunCache $run
}
```
