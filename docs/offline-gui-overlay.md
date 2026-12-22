# 安装版 GUI 离线编译

安装版在本机验证编译器、GUI 来源、标签、提交和完整文件树后，才把 GUI 作为临时路径依赖交给 Wang。应用仍保留原始 Git 声明和 `wang.lock`。普通源码开发继续校验原有 Git 缓存。此功能仅覆盖已接入 `Invoke-BeBuildBin -LockedEditor` 或 `-LockedGui` 的工程，直接运行 Wang 不会自动使用覆盖层。

## 用法

完整安装默认读取 `bootstrap/<目标>/runtime.json` 和本机私有运行时目录。需要指定位置时，只使用已验证的绝对路径。下面的示例要求安装介质或私有缓存已经齐备。

```powershell
$env:BLACKENGINE_BUNDLE = $trustedBundle
$env:BLACKENGINE_RUNTIME_ROOT = $privateRuntime
$env:BLACKENGINE_OFFLINE = '1'
pwsh -NoProfile -File tools/desktop-runtime.ps1
pwsh -NoProfile -File tools/be.ps1 demo dungeon check
```

安装版源码编译在 macOS 与 Linux 上仍需可用的本机链接工具。GUI 不需要用户另装 Git。本机运行已准备好的[桌面探针](desktop-runtime.md)也不需要编译器。

## 构建与缓存边界

1. [工具链入口](../scripts/guard.ps1) 验证安装清单和私有运行时。 [GUI 解析](../tools/resolve-gui.ps1) 用消费工程锁对照安装清单，并校验安装目录文件树。版本冲突或损坏直接报错。
2. [增量构建](../scripts/build-cache.ps1) 先核验真实根目录、编译器、构建入参、文件摘要、覆盖脚本摘要和已缓存产物。索引使用 `@gui/src/gui.wang` 等逻辑名称。缓存有效时不复制源码。
3. 首次构建或需要重编时，[覆盖层](../tools/bootstrap/overlay.ps1) 在独立受管目录按单行相对导入和本地包声明递归复制关联 Wang 文件、清单和锁。只在副本里改写 GUI 绑定。共享 GUI 的其他包必须锁定完全相同的来源、版本和提交。
4. Wang 依照镜像中的真实入口执行 `symbols`、严格所有权检查和原生编译。缓存记录原始文件的摘要。生成前后比对镜像与原始内容，并拒绝多余文件、链接、跨根路径及夹带的其他 Git 源。退出时释放镜像。

当前只支持引擎根目录下的受支持项目和编辑器。限 1024 个文件、单文件 2 MiB、总计 32 MiB。仅支持已使用的单行导入语法和本地路径包，遇到不识别的导入、嵌入文件指令或额外依赖需先补受控输入规则。资源、字体、插件、测试目录和整个工作区不会被整体复制。只读安装源以外的自定义工程、其他仓库和直接 Wang 命令未验证。

## 离线复验

从源码工作区运行，准备阶段需能在本机核验原始 Git 缓存。测试只在受管临时目录准备本机离线副本，随后清空 PATH，保留本机 CC 的绝对路径。仅检查导入和防护时用 `-InspectOnly`。

```powershell
pwsh -NoProfile -File tools/test-gui-overlay.ps1
```

macOS Apple M4 上实测 [测试脚本](../tools/test-gui-overlay.ps1) 的一组冷构建与热命中。每组都检查同一缓存键和原生二进制 SHA、热编译耗时为 0，索引中无临时路径。越界入口、错误 GUI 来源、镜像新增文件和内容篡改均被拒绝。清单与锁摘要不变。

| 消费入口 | 镜像文件 | 首次构建 | 缓存命中 | 无窗口结果 |
|---|---:|---:|---:|---|
| editor/tests/DesktopRuntimeProbe.wang | 19 | 3178 ms | 64 ms | AppKit/CGL 状态报告 |
| packages/BlackEngine-Dungeon2D/demo/main.wang | 24 | 2763 ms | 53 ms | 第二层 24 步，digest 165432782 |

另对 TidalGarden 的离线镜像做了严格检查，64 个模块通过，包括同锁的 skinned-mesh。没有在这一组重复编译或打开 3D 场景。表内时间仅为测试时单次构建调用，不含制作临时安装介质的开销。完整编辑器原生运行、无开发环境的干净系统、正式安装流程、Windows 和 Linux 均未验证。
