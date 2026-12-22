# CharacterCrowd 多角色性能场景

在 BlackEngine 仓库根目录使用 PowerShell 7.7+。本场景独立于单人查看器，有自己的窗口、多人着色器、角色批次和输出目录。

首次运行先做无窗口检查，再启动场景。

```powershell
pwsh -NoProfile -File ./packages/skinned-mesh/tests/CharacterCrowd/run.ps1 -Mode check
pwsh -NoProfile -File ./packages/skinned-mesh/tests/CharacterCrowd/run.ps1 -Mode play
```

默认进入 100 人远景。数字键 1 到 5 依次选择 25 人原模、100 人原模、100 人远景、256 人和 1024 人。P 切换后处理，H 切换统计，空格暂停，Esc 退出。窗口标题随系统语言切换，支持 `-Language zh-CN`、`zh-TW` 和 `en`，其他语言回退到英文。运行期限默认 600 秒，可用 `-Seconds` 调整。

初始窗口按当前桌面工作区扣除标题栏和边距后选取 16:9 内容区。macOS 使用 Retina 背板。改变窗口大小或屏幕倍率时，查看器更新视口和渲染目标，保留当前动作与动画时钟。窄窗会拉远相机以保持队列横向间距。

交互查看器默认 **2×**。按 **M** 循环切换 2×、3×、1×，右上角显示当前倍率。倍率作用于窗口逻辑宽高，窗口尺寸保持不变，最终输出始终使用实际背板像素。以 960×540 逻辑窗口为例，2× 渲染为 1920×1080，3× 为 2880×1620。控制台分别记录渲染尺寸和背板尺寸。操作界面使用逻辑坐标。

## 本地依赖

同级目录需有 `wang` 与 `BlackEngine-template-AnimGirl`。GUI 依赖由 [skinned-mesh 清单](../../wang.toml)和[锁文件](../../wang.lock)确定。多人场景复用本机单人模板的模型适配、动画、相机、水面和渲染环境。模板无需导入本目录。

资源默认来自用户下载目录下的 `少女前线 AK-74M`，可用 `-Art` 指定其他同结构目录。启动时调用模板的无窗口 `-Mode bake` 校验本地资源与烘焙缓存，然后按 SHA-256 增量复制主 FBX、配套 PNG 和可见性数据到本目录的 `build/`。使用 `-Staged` 会直接读取已暂存的模板数据，仍校验 FBX 和可见性摘要。源文件变化后请去掉此参数。

编译、运行和截图分别使用模块的包根、场景目录和场景内 `build/`。不要提交本地素材、生成的 FBX 缓存、截图或二进制文件。

## 验证入口

| 模式 | 范围 |
|---|---|
| `prepare` | 只校验并暂存素材 |
| `unit` | 严格所有权及 VM、native 阵型、工作区和窄窗测试 |
| `lod` / `atlas` | 分别核对远景网格重映射、骨骼图集采样 |
| `build` | 仅构建查看器、基准和读回程序 |
| `check` | 以上无窗口检查及构建 |
| `proof` | 打开窗口并依次切换五档，保存 100 人远景原图到 `build/formation.png` |
| `proof-readback` | 检查该原图和亮暗像素，生成缩小的审阅图 |
| `bench` | 运行完整场景对照、实例可见性读回和分段计时 |
| `time` / `stages` | 分别跳过首组图像对照、仅测后半段性能项目，两者都需要 GL 窗口 |
| `readback` | 校验已有的 100 人原模、100 人远景及 1024 人远景 PNG |

```powershell
pwsh -NoProfile -File ./packages/skinned-mesh/tests/CharacterCrowd/run.ps1 -Mode bench -Staged
pwsh -NoProfile -File ./packages/skinned-mesh/tests/CharacterCrowd/run.ps1 -Mode readback
```

实测时区分原始网格和远景网格。256 与 1024 人档只绘制远景基础通道。骨骼图集复用 120 个相位，角色数量不能代表独立动画求解次数。`gpu-query` 只在驱动支持时输出，`sync-wall` 计入等待时间。仅构建或无窗口通过不能证明 GPU 呈现速度。

历史基准采用 1920×1080 客户区。基准和 `proof` 始终按原生背板像素绘制，不受 M 键影响。当前基准分别打印 `logical` 和 `backing`，请使用相同物理尺寸的数据进行比较。读回入口按 3840×2160 像素上限约束初始窗口。基准期间改变背板尺寸会中止计时，避免混入其他分辨率。审阅图只用于快速查看，细节请打开原始 PNG。
