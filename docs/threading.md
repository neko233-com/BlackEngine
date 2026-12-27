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
- 独立项目 FlyPet 通过 Wang AOT 调用相同的启动策略。Apple 设备由主线程编码，再按所选拓扑提交。Android 使用 Vulkan，Windows 使用 D3D12。原生通用模板的跨平台实现见主仓 main 分支。

本次 FlyPet 极高档 iOS 模拟器长测 30 秒，P99 16.722 ms，最长 23.485 ms。包含短测在内的 3,681 个战斗间隔均未超过 25 ms。已通过真实线程 ID 区分游戏、编码、提交和四个场景加载线程。登录页另有一次 33.347 ms 间隔。以下为此前版本的记录。

## iOS 模板构建与复验

模板导出需要与 `tools/ios/WangEmbed.h` 匹配的 Apple Embed ABI 2 发行清单和平台库。源码宿主默认读取兄弟仓库的 `wang/target/be-embed-release-1.0.0/be-embed-release.json`。可用 `BE_APPLE_EMBED_RELEASE` 选择已核验的发行目录。`BE_WANG_EMBED_LIB` 如有指定，必须匹配清单内的模拟器库。打包时分别校验头文件、模拟器与设备的静态库。导出内的收据用于检查文件一致性，使用者仍须确认导出来源可信。未签名包的测试不能证明真机运行表现。

本轮在 Apple Silicon 上实测以下路径。

- Wang Release 1.0.5 和 1.0.4 的 Preload、FilePreloader 和 FilePool 均通过所有权检查、VM 与 native 测试。两个读取槽完成 32 次实际 PNG 读取，核对了线程 ID、文件内容和请求代数。
- iOS 模板用 ABI 2 静态库和 WBC 在无窗口宿主验证 128 个并发调用、销毁期间的调用和旧句柄拒绝。项目身份测试通过 50 个无效输入检查，模拟器 App 和未签名设备 IPA 均可构建。
- FlyPet 的 iOS 模拟器探针检查游戏、渲染和四个加载线程的标识。九组测试共 3,472 个战斗回调间隔，最长 22.617 毫秒。主机 AOT 线程适配层通过 ThreadSanitizer 检查。未对图形驱动或整个嵌入运行时做线程检测。
- Web 通过 54 项无窗口测试和 1,120 帧持久会话测试。大块同步解码仍会占用当前事件循环，需要拆分工作或控制单次数据量。

在 Apple Silicon 宿主运行 `pwsh -NoProfile -File tools/ios/test-logic-thread.ps1` 复测真实 WBC 的线程归属、关闭和失败路径。运行 `pwsh -NoProfile -File tools/test-player-identity.ps1` 复测工程导出，使用导出目录的 BlackEngine-iOS.zip 作为 `tools/ios/build-sim.ps1` 与 `tools/ios/build-ipa.ps1` 的 -Package 参数。两个构建均不要求启动游戏。
