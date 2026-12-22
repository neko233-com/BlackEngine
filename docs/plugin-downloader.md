# 下载并离线使用 Wang 插件

在**使用插件的工程根目录**运行 `be plugin`。它下载固定提交的公开 Wang 源码包，校验后写入新的本地目录。工程的 `wang.toml` 和 `wang.lock` 保持原样。需要使用插件时，先审查源码，再显式添加本地路径依赖。

## 选用下载器

桌面版 `Full` 默认包含 `tools/plugin.ps1` 和 `bootstrap/<target>/bin/WangFetch`，Windows 程序带 `.exe` 后缀。`Core` 默认不含下载器。制作桌面版时可为 Core 加 `-WithDownloader`，或为 Full 指定 `-WithDownloader:$false`。在引擎仓根检查计划即可，不会安装或下载。

```powershell
pwsh -NoProfile -File ./tools/desktop-distribution.ps1 -Action Plan -Profile Core -WithDownloader
pwsh -NoProfile -File ./tools/desktop-distribution.ps1 -Action Plan -Profile Full
```

[命令入口](../tools/be.ps1)需要 pwsh 7.7+。[宿主脚本](../tools/plugin.ps1)会查验安装清单中的预编译程序，缺组件时直接提示。已包含下载器的桌面版在使用时不需要 PATH 上的 Git、Wang、cc、Node 或 curl 命令。联网时 Windows 使用 WinHTTP，macOS 和 Linux 需要系统 libcurl 及 C 运行库。离线复核跳过网络初始化。

在 BlackEngine 源码仓运行时，宿主调用兄弟仓 `../wang/scripts/wang-fetch.ps1` 通过本机编译器构建或复用缓存。要保留 `../wang/tools/wang-fetch` 和它依赖的 Wang 库。构建过程需要 Wang 与原生工具链。选择插件下载镜像不会更改 `be setup` 的工具链来源，也不会改变 `wang get` 的解析器。现有 `wang get` 仍按自身的 Git 安装流程处理。

## 单包

下面以 [Editor 锁文件](../editor/wang.lock) 中的 `wang-gui` 为例。在 pwsh 中把 `$be` 设为安装目录或引擎仓库下 `tools/be.ps1` 的绝对路径。命令使用当前目录作为写入根。设置了 `WANG_SANDBOX` 时，确保所选根与显式沙箱一致。

```powershell
$be = (Resolve-Path ./tools/be.ps1).Path   # 在引擎根执行此行
# 接下来切换到自己的消费工程根目录，再运行以下命令。
$url = 'https://github.com/neko233-com/wang-gui.git'
$pin = 'd5f037eefcd5cc2ed35bdf85750c167936e8bda3'
& $be plugin inspect $url --tag v0.4.0 --commit $pin
& $be plugin fetch $url --tag v0.4.0 --commit $pin --into Gui040
```

- `inspect` 只查询服务端宣告的引用，返回 `ref`、`want` 和 `commit`。可选 `--commit` 用于比对已有的可信值。不能把服务器本次返回的值当作独立的发布者证明。
- `fetch` 必须给出可信的 40 位小写十六进制提交和 `--into`。从 `--tag NAME`、`--branch NAME` 和 `--ref REF` 中选一个，省略时为 `HEAD`。嵌套包可指定 `--subdir libs/mathlib`。
- `--mirror URL` 接收完整的 Git 仓库端点。指定后只请求该镜像，保留原 URL、引用与提交校验。HTTPS 原站只允许 HTTPS 镜像。当前只支持公开、提供浅层 SHA-1 仓库的 Git smart HTTP(S)，不跟随重定向，不接收账户或令牌。
- 清单和目标使用相对路径，父目录须已存在且无链接。首次写入选择不存在的目标。成功时读取返回 JSON 或 `Gui040/index.json` 的 `entries[0].package`，相对 `Gui040` 解析。示例单包路径如下。

```toml
[dependencies]
gui = { path = "Gui040/0/package" }
```

## 批量获取和复核

在消费工程根保存 UTF-8 文件 `plugins.json`。每行请求包含 `url`、`ref`、`commit`，可加 `mirror` 和 `subdir`。上限为 64 项、256 KiB。这份独立清单使用 `wang-fetch/1` 格式。

```json
{
  "format": "wang-fetch/1",
  "packages": [
    {
      "url": "https://github.com/neko233-com/wang-gui.git",
      "ref": "refs/tags/v0.4.0",
      "commit": "d5f037eefcd5cc2ed35bdf85750c167936e8bda3"
    }
  ]
}
```

```powershell
& $be plugin batch plugins.json --into Libs --jobs 2
& $be plugin verify plugins.json --into Libs
```

只有 `batch` 接受 `--jobs`，可设 1 至 4，默认 2。五个请求字段完全相同的项共享一个 `slot`，`entries` 仍保持输入顺序。先检查整批请求，再在同级临时目录准备所有包，全部成功后一次改名。遇到失败查看返回的 `error`，若附有 `cleanupRequired`，检查指明的未清理暂存目录。

再次使用同一目标时，工具检查 `index.json`、各槽的 `receipt.json`、文件集合、内容摘要与包入口。通过后返回 `reused=true`，不发网络请求。`verify` 只复核已有目录，缺失时报错。目录损坏、清单不同或更换版本时不会覆盖现有安装。为新版本选择新目录，验证后再切换本地依赖，回退时指回旧目录。离线验证检查本机文件与收据的一致性，无法独立证明发布者身份。

## 下载了什么

`fetch` 请求一个引用的浅层 Git PACK，引用宣告上限 1 MiB，上传包服务响应上限 32 MiB。浅层请求限制历史深度，仓库里的测试、美术文件等仍可能随 PACK 传输。写入 `package/` 时只保留独立的 `wang.toml`、从 `src/` 下生产入口可达的 Wang 源码，以及受支持的包根 LICENSE 和 NOTICE 文件。包需要合法名称和版本，不支持外部依赖。生产模块内嵌测试会被拒绝。测试目录、示例、素材和 `.git` 不进入该源码包。需要额外字体等资源的工程仍需单独准备这些资源。

此前在 Apple M4 上经 HTTPS 获取上述 `wang-gui` v0.4.0 固定提交。`receipt.json` 记录收到 15,024,380 字节的 PACK，最终 `package/` 保留 10 个文件，合计 196,286 字节。**裁剪发生在写入消费目录时**，网络仍传输了整个浅层 PACK。两个数字分别不含 HTTP 开销及本地索引、收据。该公开仓库样本只检查了落盘结果，没有执行下载内容、替换 Editor 依赖或向 Player 提供热更新。

## 如何复验

在 BlackEngine 源码仓根按需要选择测试。两者都在临时目录使用本地 HTTP 服务，Git 用于生成和服务夹具。客户端 PATH 单独清空。测试结束后清理临时内容。

```powershell
pwsh -NoProfile -File ./tools/test-plugin-downloader.ps1
pwsh -NoProfile -File ./tools/test-desktop-ready.ps1
```

2026-12-22 的本地回环验收使用 [Wang 1.0.0 Release](desktop-distribution.md#m4-桌面验收)。公开 HTTPS 样本沿用此前记录。

| M4 本机有界样本 | 首批 | 再次使用 | 验收范围 |
| --- | ---: | ---: | --- |
| [源码构建的客户端](../tools/test-plugin-downloader.ps1) | 1,143 ms | 514 ms | 每个回环请求设置 120 ms 延迟。验证镜像、重复项映射 `0,1,0`、包内文件清单和失败恢复。 |
| [临时 Full 桌面版](../tools/test-desktop-ready.ps1) | 938 ms | 514 ms | 每个回环请求设置 150 ms 延迟。通过随包入口运行 `be plugin batch`、`verify`，确认消费目录无测试或 Git 元数据，使用前后发行目录摘要一致。 |

每组各输入 3 项，去重后为 2 个库，峰值并发 2，首次共 4 个请求，复用和复核新增 0 个请求。源码客户端另测了 HTTP 503、传输中断（libcurl 18）、错误提交、清单冲突和本地文件被改写。失败批次没有发布半成品，已有有效目录可复核。恢复开发工具路径后，独立工程引用两个自建夹具包，VM 与 native 都输出 `two-packages-46`。`-TransportOnly` 跳过消费测试。

两组延迟和计时边界不同，不用于推断公网速度，也不与旧版编译器的计时直接比较。Windows、Linux 原生传输、签名安装程序及跨平台代理环境尚未实测。
