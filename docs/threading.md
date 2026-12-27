# 游戏逻辑、渲染与设备提交

`src/runtime/ExecutionPlan.wang` 在启动时根据逻辑核数、内存和宿主可提供的功耗或温度限制选择拓扑。运行过程中不迁移图形上下文，不改变模拟步长、采样、分辨率或画质。线程数是预算，不能用于推算帧率。

| 条件 | 拓扑 | 线程归属 |
|---|---|---|
| Web 或单核 | solo | 三个阶段在同一执行线程 |
| 至少六个逻辑核、6 GiB 内存且未受限 | split | 逻辑、渲染准备、设备提交各有所有者 |
| 其他原生设备 | paired | 逻辑独立，渲染和设备提交合并 |

`Lanes` 与 `Loaders` 使用 MiB，`Threading.Choose` 和 `Create` 使用字节。Web 加载线程预算为零。原生受限、至多双核或内存低于 3 GiB 时建议一个加载线程，高档四个，其他两个。文件读取池需要由宿主显式启动。后台工作和分帧调度见[资源预取](asset-preload.md)与[分帧任务](frame-scheduler.md)。

`Threading.StartFrame → SubmitRender → SubmitRhi → EndFrame` 检查阶段顺序。`Actual` 和 `Physical` 报告逻辑映射，创建该状态不会启动系统线程。`Queue` 只允许同一所有者或已同步的宿主访问。线程间交接使用通道、受保护的邮箱或有界帧槽。同步交接会等待本帧工作结束，不能保证跨帧重叠。

## 宿主行为

- iOS 模板由每个 Wang 会话独占一个 pthread，主线程编码 Metal 命令。该模板至少使用 paired。高档在独立 pthread 上按 FIFO 提交，资源槽保留到 GPU 完成回调，暂停和关闭前排空提交。
- Web Player 逻辑、呈现和异步更新都使用同一事件循环，不创建 Worker。浏览器内部的网络、音频和驱动线程由浏览器管理。耗时解码仍需主动分帧。
- Android API 26 使用 SurfaceView。Vulkan 设备由常驻 RHI 线程独占，Choreographer 在该线程驱动帧循环。split 下逻辑和渲染准备各有一个固定线程。逻辑至多领先一帧，切换资源前等待逻辑交接，回读探针按同帧同步。纹理转移与首次采样写入同一命令缓冲区，旧资源等最后使用它的帧围栏完成再回收。重建交换链和关闭设备时才等待设备空闲。
- Windows 默认 D3D12。高档在 RHI 线程执行命令队列与围栏信号，等待提交返回后在窗口线程 Present。显式选择的旧 WGL 后端保持原上下文归属。
- macOS Metal 和 Linux Vulkan 由窗口线程持有图形设备。高档把会话调用、相机与角色变换准备分给两个独立线程。设备线程负责逐顶点应用变换、上传与绘制。此处有同帧同步屏障。

## 无窗口复验

- 在引擎目录使用当前 Wang Release，对 tests/ 下的 Threading、DesktopFrame、FrameScheduler、GridSearch、AssetPump、Preload、FilePreloader、FilePool 分别运行 `wang test tests/名称.test.wang` 和附加 `--native` 的测试。
- `pwsh -NoProfile -File tools/test-web-game-abi.ps1` 验证真实导出、单线程预取和分帧顺序。ABI 1 由宿主逐项异步执行排定的批次，ABI 2 可在回调间保留调度器。
- `pwsh -NoProfile -File tools/ios/test-logic-thread.ps1` 验证 WBC 调用、时钟、照明、提交、背压与关闭。Windows 桥见 `tools/windows/test-embed-bridge.ps1`。InteropOnly 只验证接口兼容性，正式打包仍必须匹配编译器与运行库清单。
- Android 的 FramePipelineTest 和 VulkanLoopTest 分别验证帧交接与表面生命周期。Apple Silicon 可用 `pwsh -NoProfile -File tools/android/test-vulkan-offscreen.ps1 -Ndk <NDK目录> -Jdk <JDK目录>` 运行 MoltenVK 无窗口验证。该测试只替换窗口与资产读取，使用正式着色器与 Vulkan 命令。Android 驱动、设备功耗和实际帧率需要单独实测。
