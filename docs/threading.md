# 游戏逻辑、渲染和设备提交

BlackEngine 把每帧工作划分为 Game、Render 和 RHI 三个阶段。逻辑产生绘制数据，渲染器读取完整数据并编码，RHI 向图形设备提交命令。后台文件和资源任务有各自的执行预算。

## 已接入的宿主

| 路径 | 游戏逻辑 | 渲染与提交 | 资源 |
|---|---|---|---|
| iOS 原生模板 `tools/ios/WangGame.swift` | 每个 Wang 实例独占一个 pthread | 主线程读取同步调用的结果并调用 Metal | 宿主按需调度 |
| FlyPet iOS 独立 AOT 项目 | 独立常驻线程持有游戏堆 | 主线程获取 drawable，等待本帧结果后编码与提交 | 四个复用的准备线程，批量图片解码另由系统队列执行 |
| Web Player | 同一事件循环 | 同一事件循环 | 异步加载与可选签名更新也走该事件循环 |

iOS 原生模板和 FlyPet 使用不同的宿主绑定。模板在创建会话前验证嵌入库的 ABI 版本，当前要求 ABI 2。调用返回前，借用的输出指针必须保持有效。销毁时先撤销句柄，再等待已经接受的操作并回收线程。FlyPet 使用静态 Wang AOT，主线程拿到本帧结果再提交。两个路径都避免积压多帧输入，耗时很长的单步仍会延迟同帧渲染。没有独立 RHI 线程。

Web Player 无需创建 Worker。浏览器自身的网络、音频和图形驱动线程不受游戏调度器管理。支持 Wang 并发运行时的原生程序可以选择[小文件读取池](asset-preload.md)，文件池不会自动接管所有宿主的资源。

## 逻辑协议

`src/runtime/Threading.wang` 记录宿主选择的拓扑与阶段，调用 `StartFrame → SubmitRender → SubmitRhi → EndFrame`。阶段错误可通过 `Rejected` 查询。`Queue` 使用普通 List，仅在同一所有者或宿主提供同步的边界上访问。物理线程间传递消息应使用受保护的邮箱或通道。

| 模式 | 含义 |
|---|---|
| solo | 三个阶段共享一个线程 |
| paired | 逻辑独立，渲染和设备提交共享线程 |
| split | 三个阶段各占一个线程 |

`Actual` 和 `Physical` 返回所选拓扑中的数量和编号。创建逻辑状态不会启动任何系统线程。核验宿主要读取运行时线程 ID、检查交接顺序并验证停止路径。下表是资源规划建议，其他平台的物理接线仍需按宿主单独验证。

## 平台能力与并行预算

`Threading.Create(os, arch, target, logical, memory_bytes)` 生成纯数据 `Profile`；`Threading.Detect()` 从 `Runtime.Platform/Cpu/Memory` 探测。

| 平台 | 逻辑车道 | 建议拓扑 | 计算 worker | 说明 |
|---|---|---|---|---|
| 桌面（Windows/macOS/Linux） | Game/Render/RHI | split（≥3 核）/ paired（2 核）/ solo（1 核） | `min(192, CPU×2) - 1`，预留 1 个交互线程 | 计算任务按 worker 上限切分 |
| Android / iOS | 同上 | paired（Render+RHI 合并） | `min(6, CPU×2) - 1`，最低 1 | 预留主/UI 线程，控制发热和核心占用 |
| WebGL / WebGPU / wasm | 同上（协议不变） | solo（三车道共享唯一线程） | 1 | `PlanTasks/SplitChunks` 退化为串行单块 |

`PlanTasks(profile, n)` 与 `SplitChunks(profile, total, min_chunk)` 输出 `workers/tasks/serial/chunk`，任何宿主都不能超过其 worker 预算；单线程/Web 宿主始终 `serial=true`、`workers=1`。测试：`tests/Threading.test.wang`。

## Linux x64 实测（2026-12-19）

- VM（解释器）：`wang test tests/Threading.test.wang -q` → 8 passed, 0 failed。
- native（`--native` 测试宿主编译出的 AOT 二进制）：`wang test tests/Threading.test.wang -q --native` → 8 passed, 0 failed, 0 unsupported。
- 独立 AOT：`wang build-bin <driver> --backend native --no-plugins` 生成 Cranelift 可执行文件后直跑，profile/plan 断言全部通过。
- `Detect()` 在本机返回 `os=linux arch=x86_64 target=x86_64-unknown-linux-gnu logical=4 mode=split max_workers=8 compute_workers=7`，与桌面档规则一致。

未验证：真实 OS 线程绑定/优先级、移动与浏览器宿主的 `Thread.AvailableParallelism` 取值、跨进程线程竞争；本层只做逻辑车道与预算计算，不启动物理线程。

## iOS 模板构建与复验

模板导出需要与 `tools/ios/WangEmbed.h` 匹配的 Apple Embed ABI 2 发行清单和平台库。源码宿主默认读取兄弟仓库的 `wang/target/be-embed-release-1.0.0/be-embed-release.json`。可用 `BE_APPLE_EMBED_RELEASE` 选择已核验的发行目录。`BE_WANG_EMBED_LIB` 如有指定，必须匹配清单内的模拟器库。打包时分别校验头文件、模拟器与设备的静态库。导出内的收据用于检查文件一致性，使用者仍须确认导出来源可信。未签名包的测试不能证明真机运行表现。

本轮在 Apple Silicon 上实测以下路径。

- Wang Release 1.0.5 和 1.0.4 的 Preload、FilePreloader 和 FilePool 均通过所有权检查、VM 与 native 测试。两个读取槽完成 32 次实际 PNG 读取，核对了线程 ID、文件内容和请求代数。
- iOS 模板用 ABI 2 静态库和 WBC 在无窗口宿主验证 128 个并发调用、销毁期间的调用和旧句柄拒绝。项目身份测试通过 50 个无效输入检查，模拟器 App 和未签名设备 IPA 均可构建。
- FlyPet 的 iOS 模拟器探针检查游戏、渲染和四个加载线程的标识。九组测试共 3,472 个战斗回调间隔，最长 22.617 毫秒。主机 AOT 线程适配层通过 ThreadSanitizer 检查。未对图形驱动或整个嵌入运行时做线程检测。
- Web 通过 54 项无窗口测试和 1,120 帧持久会话测试。大块同步解码仍会占用当前事件循环，需要拆分工作或控制单次数据量。

在 Apple Silicon 宿主运行 `pwsh -NoProfile -File tools/ios/test-logic-thread.ps1` 复测真实 WBC 的线程归属、关闭和失败路径。运行 `pwsh -NoProfile -File tools/test-player-identity.ps1` 复测工程导出，使用导出目录的 BlackEngine-iOS.zip 作为 `tools/ios/build-sim.ps1` 与 `tools/ios/build-ipa.ps1` 的 -Package 参数。两个构建均不要求启动游戏。
