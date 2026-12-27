# 资产预加载

在同一个帧回调或事件循环中管理队列。工作线程只拿任务票号和本次读取的输入，完成后将票号和独立结果交还给调度线程。平台设备对象、网络请求和文件归宿主所有。加载器不会自动替换运行中的场景。

## 选择接口

| 需求 | 入口 | 宿主职责 |
| --- | --- | --- |
| 纹理、网格、音频或自定义资产 | `src/assets/AssetPump.wang` | 使用已有路径索引、句柄、事件与版本号。按设备限制并行数，接收数据后检查完成结果 |
| 小型本地文件 | `src/assets/FilePreloader.wang` | 仅用于支持 Wang Task 的运行时。把结果及时转移到自己的句柄表 |
| 原生设备相关的资源组 | `src/assets/Preload.wang` | 注册整数键，后台创建资源，由唯一渲染线程发布 |
| 无工作线程的浏览器 | `web/AssetPreload.wang` | 通过浏览器事件循环让出执行权，异步读取，禁止同步网络请求 |

## 路径请求

1. 创建 `p = pump.New(workers,capacity)`。容量覆盖等待中和运行中的任务。数值较大的优先级先执行，同优先级按提交顺序执行。必需项优先于预取项。有多个并行槽时至少留一个执行槽给必需项。调用者仍应为必需项留出队列容量。
2. `pump.Request(p,path,priority,speculative)` 返回 Manager 请求号。命中时立即得到 done 和已获取引用的句柄，重复在途请求共享一次读取及一次引用。需要独立持有时显式 Acquire。容量不足会报告 failed。
3. 每轮 `pump.Begin(p,budget)`，反复 `pump.Claim(p)` 至返回 -1。把票号和 `pump.Path(p,ticket)` 发给后台。budget 限制新任务数，不是耗时上限。workers 为零时单次只发一个异步操作，必须在下一轮回调继续。大块 CPU 解码仍需拆分。
4. 在调度线程调用 `pump.Complete(p,ticket,size,stamp,hash)`。只有返回 true 才发布资源。失败用 `pump.Fail`。取消用 `pump.Cancel(p,requestId)`，执行中的操作仍须回传完成或失败。过期票号、重复完成及等待期间发生的内容版本变化都不会覆盖新结果。
5. `pump.Release(p,handle,limit)` 把最后一个引用交给闲置缓存。处理它返回的非负句柄，释放相应宿主资源。预算缩小时反复调用 `pump.Trim(p,limit)`，直到没有超额资源。只缓存一份载荷。预算按件数计算，大小悬殊的资产还需要宿主计量显存。请求和事件已消费且任务全部结束后调用 `pump.ClearHistory(p)`，已有句柄和请求号序列继续有效。

## 原生文件和设备资源

`files.New(2,16,65536)` 可以同时读取两个最大 64 KiB 的文件。通过 `pump.Request(reader.loader,...)` 排队，每帧调用 `files.Begin(reader,budget)` 并在有消费预算时调用 `files.Poll(reader)`。返回非负请求号时，检查 Manager 状态，成功时在下一次 Poll 前用 `files.Take(reader)` 取走数据。取消后仍要轮询直至 `files.Active(reader)` 归零。输入必须是受信任且不可变的普通文件。读取前检查文件类型及大小。运行时的文件接口通过不可变十六进制字符串传输数据，单文件上限 1 MiB，取数据时仍有解码开销。

大文件、GPU 资源和裁剪过的原生 AOT 宿主直接使用平台的读取与上传接口。以 FlyPet 的原生 Metal 适配为例，独立队列使用 `Begin` 和 `TryStart(q,key,speculative,limit)`，只保留已发出的请求。未获得票号时下一帧根据最新选择重试。不要在同一个队列混用即时和排队两种模式。完成后用 `Finish` 归还槽位。未使用的资源组用 `Keep` 保留，`Take` 移交给活跃场景，`Trim` 逐个回收。内存压力不应触发渲染线程等待后台任务。

## Web

导出器生成 Wang 调度程序并记录摘要。浏览器复用已有运行时，纯烘焙场景带一份运行时。宿主验证程序摘要后创建调度器。每批请求提供 run(signal)、整数 priority 和布尔 speculative。启动资源、光照着色器和虚拟几何体按批次调度。单个调度器同一时间处理一批，按请求的原始索引返回结果，每个任务间让出事件循环。取消信号由异步读取函数处理。任务失败或取消后可发起下一批。资源缓存继续使用原有路径去重、内容校验与 LRU。单线程并不要求平台禁用 Worker，也不意味着网络请求本身必须阻塞。

## 无窗口复验

运行 `wang check tests/Preload.test.wang --ownership` 和 `wang test tests/Preload.test.wang -j 1`，后者再加 `--native`。对 AssetManager、AssetPump、FilePreloader 采用相同步骤。Web 运行 `pwsh -NoProfile -File tools/test-web-game-abi.ps1`。对已导出的独立目录将 BE_PRELOAD_STAGE 指向该目录后运行 `node --test web/asset_cache.test.mjs`。
