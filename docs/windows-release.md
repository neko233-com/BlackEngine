# Windows x64 工具发行

本页适用于 BlackEngine 引擎、编辑器和 PM。游戏导出仍走[玩家流程](windows-player.md)。

## 安全查看计划

在仓库根目录运行。以下命令可在其他平台查看清单与 WiX XML。

```sh
../wang/target/release/wang run tools/be.wang -- plan --target windows-x64
../wang/target/release/wang run tools/be.wang -- msi-plan --target windows-x64
../wang/target/release/wang run tools/be.wang -- self-test
```

## 生成发行物

在原生 Windows x64 主机上，设置 `WANG_EXE` 指向已核验的 Wang Release，并用 `WIX_EXE` 指定 WiX 5。制包从同级 Wang 仓库读取许可和 WangFetch 源码。参见 [Windows 工作流](../.github/workflows/windows-desktop.yml)。

```bat
"%WANG_EXE%" run tools/be.wang -- prepare-gui
"%WANG_EXE%" run tools/be.wang -- editor check
"%WANG_EXE%" run tools/be.wang -- pack --target windows-x64 --out build/windows-release
```

按同一份文件清单生成 ZIP、MSI 和 SHA256SUMS.txt。制包不会启动安装程序。下文的旧路径供历史版本核对使用。

### Windows x64 创作工具

Full 只包含 Windows 平台声明、原生应用和经过审核的创作文件。首次编译使用按宿主下载的 Wang 编译器。需要嵌入式接口时，可执行 `be.exe download install windows-embed` 获取与锁定发行版一致的 DLL、导入库和头文件。Full 不携带静态 Embed 库、编译器、PowerShell、.NET 运行时或 C# 编译器。

手动触发 Windows desktop artifacts 时，`sdk` 输入使用 [Wang 发布记录](../editor/wang-release.json) 中的完整提交。工作流验证 Wang MSI、编译器和宿主库，编译后回读 ZIP 和 MSI。WiX 和运行它所需的 .NET 仅用于 MSI 制包机。

## 使用与复验

- 解压后保留完整目录。入口为 `bootstrap/windows-x64/bin/Editor.exe`，MSI 的 **BlackEngine Studio** 快捷方式无参数直接指向该文件。启动该原生程序无需安装 PowerShell、Git、Wang 或 C 编译器。
- 安装目标为 `%LOCALAPPDATA%\Programs\BlackEngine`，沿用独立的 BlackEngine Tools 升级标识。
- 使用下载中心按需安装对应平台 SDK。工程保存在发行目录外。
- 请将跨平台清单检查和原生 Windows 的安装、升级及卸载证据分开记录。

- Windows Installer [按前三段比较版本](https://learn.microsoft.com/en-us/windows/win32/msi/productversion)。本工具的 `X.Y.Z-preview.N` 映射为 `X.Y.(Z×256+N)`，正式版取 N 为 255。X、Y、Z 限 0 到 255，预览号限 0 到 254。发行文件名保留原始版本。
- 另行验收时，分别从解压目录和安装快捷方式打开可信的临时 2D、3D 项目，检查窗口、字体、模板、素材目录和 PM。安装版另验升级、卸载、旧产品和用户项目保留。记录实测范围，勿将计划和 XML 校验计为安装验收。
