# 通用分帧任务

`src/runtime/FrameScheduler.wang` 管理同一所有者上的可续跑工作。它不依赖资产模块、渲染设备、网络或物理线程。适用于逐批创建实体、重建空间索引、网格寻路、界面列表计算、处理后台返回的资源和清理缓存。需要在一个物理步内一致提交的状态应双缓冲或一次性提交。

## 执行方式

1. 创建 `frames.New(capacity)`。容量限制存活任务数。按需要为 Game、Render 和 RHI 逻辑线程分别持有实例。不要跨线程直接修改同一调度器。
2. 调用 `Add(s,key,priority,total,chunk)`。非负 key 由业务定义，可以重复。返回唯一正任务号，失败返回 -1。total 是正数或 -1，后者适合总量事先未知的工作。chunk 是一次最多处理的项目数。
3. 每帧一次 `Begin(s,frame,nowUs,budgetUs,maxSteps)`。宿主传入递增的帧号和单调微秒时间。预算耗尽或时钟回退时不再发放任务。要做确定性回放，可使用固定时间输入和固定片段数。
4. 反复调用 `Claim(s,nowUs)`，每次传入最新时间。返回 -1 时结束本帧服务。根据 `Key` 找到处理逻辑，按 `Offset` 与 `Count` 处理一段。上个片段尚未归还时，不能领取另一个片段或开始下一帧。
5. 调用 `Advance(s,id,used,delayFrames)`。used 可以小于授权数，有限任务达到总量自动结束。delayFrames 为 0 时可以在本帧继续，为 1 时最早下一帧运行。如果没有进展须延迟至少一帧，也可用 `Done` 提前结束。开放任务由调用方保存迭代器等状态。
6. 在片段之间调用 `Pause` 与 `Resume`。取消用 `Cancel`，任务号不复用。业务负责清理自己保存的中间状态。可通过 `Pending` 获取仍需管理的任务数。

优先级为 0 到 3，数值越大越先执行。同级轮转，等待中的任务每四帧提升一级，以免持续有新任务时低优先级工作无法运行。延迟与暂停不计入有效等待。时间预算控制何时停止领取下一片段，无法在一个任意函数中途抢占执行。耗时不稳定的工作应缩小 chunk，在片段内检查时钟并提前归还。网络或磁盘等待应交给异步宿主，见[资产预加载](asset-preload.md)。

## 一个跨帧任务

```wang
import "../src/runtime/FrameScheduler.wang" as frames;

@Version("1")

class Scores {
    sum:int64;
    fn Add(index:int64) { self.sum += index * index; }
}

// 宿主保存 s 和任务的中间状态。每帧在逻辑更新后调用一次。
fn Step(s:frames.Scheduler, scores:Scores, frame:int64, nowUs:int64) {
    if (!frames.Begin(s,frame,nowUs,300,1)) { return; }
    const id = frames.Claim(s,nowUs);
    if (id < 0) { return; }
    const first = frames.Offset(s,id);
    const count = frames.Count(s,id);
    var i:int64 = 0;
    while (i < count) {
        const index = first + i;
        scores.Add(index);
        i += 1;
    }
    frames.Advance(s,id,count,1);
}
```

上述示例假设队列只有一项工作。在宿主中创建 `const scores = new Scores { sum:0 };`，并将它传给每次 `Step` 调用。用 `frames.Add(s,1,1,1000,50)` 注册后，每帧最多处理 50 项，20 帧完成。完整的多任务例子见 `tests/fixtures/FrameSchedulerWeb.wang`。

## 寻路与资源

`src/game/GridSearch.wang` 的每张网格绑定一个调度器。行主序坐标为 y × width + x。用 `Start` 提交查询，宿主 Claim 后按 key 调用 `Step`。搜索和回溯都消耗节点配额。障碍变化后旧查询失效。结果只在 found 后可读。用网格自己的 Cancel 取消，再用 Release 释放查询。测试以十亿格稀疏空间中的短路径验证初始化无需扫描全图。两步一帧，共四帧搜索和四帧回溯。

`tests/FrameScheduler.test.wang` 示例演示共享帧预算调度 UI 和 AssetPump。FlyPet 原生适配器在提交绘制命令后分批加入已就绪的技能卡纹理并清理过期文字。待加入的纹理仍可直接按需取用。

## 复验

分别对 `tests/FrameScheduler.test.wang`、`tests/GridSearch.test.wang` 执行 Wang 的 check --ownership、test 和 test --native。Web 执行 `pwsh -NoProfile -File tools/test-web-game-abi.ps1`。ABI 2 宿主逐帧调用同一份 Wang 程序，ABI 1 在单次调用内执行完整的调度序列，检查任务轮转、暂停、提前结束、取消和最终结果。测试不需要浏览器或显示设备。
