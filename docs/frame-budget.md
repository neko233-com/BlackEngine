# 游戏帧预算与分配验证

不要从一个截图、平均帧数或模拟器的 GPU 名称推断生产性能。这组工具使用真实玩法、原生绘制或硬件 WebGPU，不启动 Editor、不改项目、不覆盖已有安装。仅运行已审查的本地工程。

## 一键复验

在 BlackEngine 根目录使用 PowerShell 7.5+。需要同级 Wang release CLI、MSVC x64、WiX、Android SDK/NDK、adb、已经开机的 MuMu、Node 22.15+、Emscripten、Edge 和可用的硬件 WebGPU。Node 需能解析 playwright-core（本次 1.58.2）；已有模块可用 NODE_PATH 指向其 node_modules 目录。工程用 build/garden-v2（demo2d）和 build/islands（demo3d），均为 GPU 实战模板、speed 1、palette 0。没有样例时用 [模板工具](projects.md) -ScenePreset gameplay 创建，**不要重建或覆盖已有项目**。

```powershell
$env:WANG_EXE=(Resolve-Path ../wang/target/release/wang.exe).Path
pwsh -NoProfile -File tools/measure-players.ps1 -MuMu -Instance 0 -Frames 1800
```

脚本依次在 Windows、Android 和 Web 测量，运行时不要切换模拟器应用。Android 安装并卸载独立、离线、随机应用 ID 的开发探针；不会向已安装的两个游戏发送测试指令。Windows 的专用 WGL 窗口隐藏；Edge 使用单独的浏览器。不是在正式安装包中植入遥测。各平台命令见 [Windows](windows-player.md)、[Android](android-player.md) 和 [WebGPU](webgpu-web-validation.md)。

第一行给出 build/frame-runs/<会话>。先读 **summary.json**，不用把逐帧数组送进 Agent 上下文。paths.json 为相对引擎根目录的六个报告路径，PNG 位于各报告同目录。每份报告附带实际计时区间、内存类型及原始测量。可直接重算，不必再运行或安装游戏：

```powershell
$run='build/frame-runs/abe6e16b8f794c5fa40fbd2c86c4baad' # 换为本机输出
$paths=Get-Content "$run/paths.json" -Raw | ConvertFrom-Json
node tools/frame-budget.mjs --matrix --max-p95-ms 20 --max-growth-mib 32 @paths
node tools/frame-budget.mjs --matrix --hz 60 --max-long-frames 0 @paths
node --test tools/texture-import.test.mjs tools/frame-budget.test.mjs
```

- 默认一键冒烟门槛：p95 ≤20 ms、末次比首次内存读数增加 ≤32 MiB；平台脚本还有独立的验收条件。没有给分析器设置限制时只输出 measured。退出 0 测量或过门槛，1 无效，2 超过设置的限制。严格模式不会删除首帧、异常帧或将它们截断。
- p50/p95/p99 用升序排列后的第 ceil(N×p/100) 项。worstSample 是原序最慢区间的零基下标。overBudget 是严格超过 1000/hz ms 的区间数，overDouble 是超过 2000/hz ms 的数量，longestDoubleRun 为最长连续次数。--max-long-frames 约束每一份报告的 overDouble，不是对平均值的约束。
- 至少 1,000 个有限正值、实际时长与样本和相符（允许 1% 或 1 ms 测量差）、三次以上内存读数；验证 PNG 尺寸、CRC、像素变化。--matrix 另检查六个不同组合、编译器 SHA-256、一致的 APK 安装摘要、活动与重置、不同截图。摘要用于比对本地证据，不是身份签名。截图最多 16 兆像素，不放宽游戏纹理的 2048 边长上限。

## 实测：2026-12-12

上面会话的 release CLI SHA-256 为 F3FA19406E7C724F44D885580D0C4FE001E0B35F6F9789EAF4F2CC3F047F4AF7。每组预热 120 帧，随后连续 1,800 帧。单位为毫秒，右列是严格超过 33⅓ ms 的次数。完整输出 summary.json，严格复验 strict.json。

| 场景 | 2D p95 / p99 | 3D p95 / p99 | 长区间 2D / 3D |
|---|---:|---:|---:|
| Windows x64，1920×1080，RTX 5070 Ti | 1.264 / 1.826 | 0.913 / 1.204 | 0 / 0 |
| MuMu Android 15，2560×1440 | 17.610 / 24.189 | 17.086 / 18.185 | 12 / 1 |
| Edge 硬件 WebGPU，1920×1080 | 4.900 / 5.300 | 4.400 / 4.500 | 1 / 0 |

**六组冒烟通过，但零长帧门槛未通过**。Windows 测输入到 SwapBuffers，含逐帧 glFinish 和玩法摘要，非实际屏幕帧率。MuMu 测相邻 GLSurfaceView 回调起点，含调度、交换和 PSS 采样；2D 最差样本 1274 为 71.954 ms，最长连续 4 次，渲染线程当次 CPU 时间 0.542 ms。该差异不能定位到 GPU、模拟器或系统调度，需单独追踪。Web 测连续提交返回时刻，最慢的 2D 区间为样本 0（37.6 ms），不是 GPU 完成时间。这三种计时不可排名，也不能把超过 16.667 ms 的次数当成屏幕丢帧数。

Windows 使用进程私有提交量，2D 增长 11,694,080 字节、3D 不变；更长的独立候选版 18,000 帧 2D 复测中末读数相同。Android PSS 变化 +192,512 / −5,792,768 字节。Web 的 16 MiB Wasm 线性内存容量未增长，不能反推 JS 堆和显存使用。尚非整日运行、真机 ARM64 或 iOS 验收。

## Wang 玩法 CPU 单独对照

```powershell
pwsh -NoProfile -File tools/test-game-budget.ps1 -Baseline ../wang/build/frame-baseline/wang.exe -Candidate ../wang/target/release/wang.exe -Frames 1800 -Rounds 7 -MinAllocationSaving 30
```

旧 CLI 需在改动前单独保存，不会自动下载或回退；本机旧版 SHA-256 为 2749F948F226249928CE90F3A0DCFA9D54E41758D3A6AC08272536E89048BBFE。两版走相同 MSVC x64 /O2、同一玩法源码和可复现输入。Wang 的 C++17 后端不再为同步定长参数列表分配临时向量。动态接口拼接、业务类、容器和字符串仍可能分配。

- 先独立计数标量和数组 operator new 请求，不含 malloc、对齐分配、系统或 GPU 内存。逐帧保存完整 68 个浮点姿态、精灵批次、每 30 帧和末帧的 BES1 状态，算 SHA-256，比对失败即停止。临时二进制轨迹在退出时清理。
- 再做 7 对交替顺序的计时，每次预热 120 帧。下表为每轮均值的中位数，含逻辑和 2D 批次生成，不含渲染、快照或磁盘写入。分配次数为 1,800 帧合计，非存活对象数。

| 模板 | new 调用旧 → 新 | 下降 | CPU 均值中位数，微秒 |
|---|---:|---:|---:|
| 2D | 3,408,606 → 447,294 | 86.88% | 408.888 → 319.486 |
| 3D | 217,032 → 119,577 | 44.90% | 17.699 → 14.741 |

证据 build/game-budget/da3d931a3e8a477ca54b8236b3ad10f8。Windows 逐帧姿态、精灵实例与两次 GPU 回读摘要另与旧 CLI 比对一致；Web 在受控输入下另验每款 1,800 次姿态、2D 252,346 条实例记录逐字节一致，见会话 parity.log。另一个针对列表方法的直接分派试验对两模板未减少分配，9 轮交替测试反而变慢，因此未采用。
