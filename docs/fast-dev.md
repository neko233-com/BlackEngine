# 同步和增量验证

从仓库根目录运行 [tools/be.wang](../tools/be.wang)。入口可直接由最新全局 Wang 运行，也可编译成本机程序。本文的 `be` 代表该源码入口。

```sh
wang run tools/be.wang -- dev
wang run tools/be.wang -- impact src/core/ObjectPool.wang
wang run tools/be.wang -- test object_pool frame_anim:frame_pool
wang build-bin tools/be.wang --backend native --no-plugins -o build/cli
build/cli/blackengine self-test
```

## 选择 Wang 编译器

[GetWang](../tools/source/Host.wang) 优先使用显式的 `WANG_EXE`，无效时直接报错。源码开发默认从 PATH 的绝对目录选择最新全局 Wang，macOS 也支持 `~/.local/bin/wang`。制包时编译器及宿主库必须符合[发行版摘要](../editor/wang-release.json)。当前源码要求支持 `const` 和 PascalCase 注解的新工具链。仅凭版本号不能判断语法支持，入口会直接编译 `Host.wang` 做能力检查。macOS 仅支持 Apple Silicon。首次构建前运行 `be prepare-gui`，它会一并准备独立的 [Spine2D](https://github.com/neko233-com/BlackEngine-Spine2D) 库。

`be editor build` 在 `build/source-editor` 生成编辑器、CLI 和本机构建所需的资源。使用 `be new` 或 `be build PROJECT` 时，源码入口会先验证工具摘要。配置了 `BE_SOURCE_FULL` 的工作流会使用指定的完整安装目录。

## 本地循环

- `dev` 核对官方主仓和分支。检测到未提交修改或 `BLACKENGINE_OFFLINE=1` 时跳过同步。干净的在线工作区只允许快进。可用 `dev object_pool` 指定引擎测试。
- `impact` 沿 Wang 相对导入寻找受影响测试。省略路径时读取暂存、未暂存和未跟踪的相关 Wang 文件。配置、运行时数据和动态依赖要另选用例。
- `test` 和 `unit` 分别执行引擎和[审核过的编辑器用例](../tools/source/editor-tests.txt)。用逗号或空格分隔，冒号后可加测试名子串。每次选 1 到 16 个用例文件。两种后端都必须成功且通过数量相同。需要自动选例时用 `test auto` 或 `unit auto`。遇到未覆盖改动时请手工指定用例。
- `shader lint` 不打开窗口。图形主机上的 `shader probe` 需要可用的 GUI 后端。`kiri windows`、`kiri linux` 和 `kiri cdn` 仅验证相应容器内的能力。
- `stage --out build/source-full` 创建本机 Full。项目命令默认使用此目录，也可设置 `BE_SOURCE_FULL` 指向同一仓库中已核验的另一份 Full。修改工具源码后，用新的输出路径重建。

## 提交和推送

提交和推送都需要明确授权。先检查远端、本地差异、未跟踪文件和实测覆盖，保留其他贡献者的改动。

## 原生增量构建

`be build` 按主入口的 Wang 依赖、清单、编译器、目标和编译环境计算缓存键。命中前核对程序 SHA-256。用 `--force` 强制重建，`--no-cache` 跳过复用。自定义 `--entry` 每次重新构建。使用 `--out build/目录` 选择输出。旧版独立脚本的命令行选项不一定适用于 Wang 入口。
