# BlackEngine 桌面工具链首启

[预编译编辑器](desktop-distribution.md)可以直接打开。安装版根目录的原生 `be` 使用 Wang 实现，和编辑器共用[下载中心](desktop-distribution.md#下载中心)。保留制包方提供的 `bootstrap/<target>/runtime.json`。

## 运行与编译

桌面 Editor 是已编译的本机应用。打开编辑器和编辑场景不需要 Wang，也不会下载 wang-gui。界面代码已经编进 Editor。引擎还保留了一份按 `editor/wang.lock` 固定的 GUI 源码，供本地编译工具和演示使用。它由 wang-gui 仓库独立维护，随引擎一起提供。

首次启动在后台准备 Wang。可用 `./be download status wang` 检查，或用 `./be download install wang --mirror /absolute/path` 从包含官方原始归档的目录安装。以下命令可直接在安装根目录执行。

```sh
./be wang status
./be wang download
./be wang verify
./be setup --offline
```

`wang status` 和 `wang verify` 只读。`wang download` 单独下载编译器发行包并核验 SHA-256，不装系统服务，不改 PATH。官方地址由 `editor/wang-release.json` 中的目标、版本和文件名确定。macOS 与 Linux 读取 tar.gz，Windows 使用 MSI 管理提取。先核对归档，再核对编译器和发行记录声明的宿主库。遇到错误不会替换已验证的文件。

`be setup` 准备或复用编译器。`be setup --verify` 校验已安装的 Wang。默认缓存位于用户的 `LocalApplicationData/BlackEngine/toolchains`，可用 `BLACKENGINE_RUNTIME_ROOT` 指定绝对路径。不同引擎版本可以复用相同目标和编译器哈希的缓存。每个运行时清单使用独立的准备目录和选择指针。安装目录可以只读。

### 离线与镜像

设为 `BLACKENGINE_OFFLINE=1` 或传入 `--offline` 即可禁止下载。可先在有网络的机器准备官方发布的原始归档，再指向存放归档的本地目录。也支持使用已解包且匹配版本的编译器目录，macOS 和 Windows 需一并提供对应的宿主库。

```sh
./be wang download --offline --mirror "/absolute/path/to/wang-release"
./be setup --offline
./be setup --offline --verify
```

可设置 `BLACKENGINE_WANG_MIRROR` 指向包含官方编译器与 SDK 归档的本地目录或 HTTPS 基址。单次 `--mirror` 优先。镜像中的文件名和摘要必须与发布记录一致。随包 GUI 源码缺失时需修复安装，它不会由镜像替换。

## 源码开发与制包

[GetWang](../tools/source/Host.wang) 读取 `WANG_EXE` 指定的编译器。没有显式配置时只使用同级 Wang 仓库的 `target/release/wang`，Windows 使用 `wang.exe`。指定的路径无效时会报错。安装版的私有工具链不会替换这个选择。

编辑器和制包会额外核对 [Wang 发行记录](../editor/wang-release.json) 中的编译器与宿主库摘要。编译器应与宿主库放在一起。使用官方发布归档或已核对的镜像，在运行前将 `WANG_EXE` 设为对应编译器的绝对路径。仅版本号相同的本地编译结果可能无法通过摘要校验。

```sh
"$WANG_EXE" run tools/be.wang -- status
"$WANG_EXE" run tools/be.wang -- self-test
"$WANG_EXE" run tools/be.wang -- prepare-gui
"$WANG_EXE" run tools/be.wang -- stage --out build/source-full
"$WANG_EXE" run tools/be.wang -- verify --out build/source-full
"$WANG_EXE" run tools/be.wang -- accept build/source-full
```

首次暂存请选择不存在的输出目录。已有暂存目录可直接执行 `verify` 和 `accept`。`accept` 使用隔离的用户目录复验启动、组件重装失败后的恢复、卸载和桌面构建。需要验证模板时加 `--demos`，并保证本地 Git 包含锁定提交。详见[桌面制包与验收](desktop-distribution.md#在临时安装目录验收-full)。

`bootstrap/<target>/runtime.json` 记录宿主、桌面应用和 GUI 归档。保持安装目录结构完整。安装损坏时请使用经过校验的 Full 安装包修复。以往版本的实测记录见 [M4 桌面验收](desktop-distribution.md#m4-桌面验收)。
