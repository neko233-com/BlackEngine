# 独立 PM 的本地存储

[PmHost.wang](../src/PmHost.wang) 只使用 Wang 和 Windows x64 原生接口。它负责命令行、文件、进程和窗口，任务字段与依赖关系由上层校验。命令行参数使用 Windows 的 Unicode 解析器，第 0 项来自当前程序的绝对路径，应用据此查找同目录的 `pm.html`。

## 文档与并发保存

`absolute(path)` 把相对路径转换为本地盘符绝对路径。读取、写入和启动窗口时逐层打开目录，拒绝网络路径、重解析点、路径别名与多硬链接文件。只支持本机固定盘和可移动盘。读取文本必须是严格 UTF-8，保留原有换行，拒绝内嵌空字符。

`read(root)` 优先读取 `PM/production.tsv`，缺失时再读取旧版 `Editor/production.tsv`。文档缺失时返回 `ok=true, missing=true, text=""`，不会新建目录。空文件、非法编码、文件超过 65536 字节或无法安全读取时，返回 `ok=false` 和错误信息。使用已有文档时，调用方还需解析并验证内容。

`save(root,expected,text)` 使用打开文档时读取的完整原文作为 `expected`。传入空字符串仅允许首次创建。更新时即使只有换行格式变化，也会判为外部改动。只有明确保存新文档才会创建缺失的 `PM` 目录。读取旧账本后首次保存会重新核对旧账本原文，在 PM 目录创建新账本，并保留旧文件。

PM 与编辑器使用同一 Windows 会话互斥锁。锁名是 `Local\BlackEngineEdit` 加上小写、反斜杠形式的完整文档路径的 SHA-256，最多等待 2 秒。写入时在同目录独占创建 `production.tsv.<随机标识>.tmp`，检查写入长度并刷盘。再核对一次旧文件，随后按临时文件句柄重命名。失败时只请求删除本次创建的候选文件，保留旧文档。最后核对完成后必须先释放旧文件句柄，未使用同一互斥锁的外部写入者仍可能在重命名前修改目标。

## 导出、缓存与窗口

- `read_file(path,limit)` 按调用方字节上限读取单个本地模板，硬上限 32 MiB。空文件或错误返回空字符串。
- `publish(path,text)` 只在已存在的目录中新建 `.html`、`.md` 或 `.json`，最多 32 MiB。路径已存在时拒绝覆盖。文档与导出均使用同目录临时写入。
- `temp_page(text)` 将页面存入 `%LOCALAPPDATA%\blackengine-PM\pages-v1`，文件名为 `pm-<SHA-256>.html`。相同内容经核对后复用。每页最多 4 MiB，最多保留 16 页。只有带本工具归属标记的目录可用。新增页面达到容量时，检查最早写入的候选文件，独占打开并核对单链接、路径和内容摘要后，按原句柄删除。不会递归清理其他文件。无法安全回收时本次创建失败。
- `window(path)` 仅接受现有本地绝对 `.html` 路径。它只查找系统 Program Files 目录安装的 Microsoft Edge，通过 `--app` 打开文件，不调用命令解释器或系统默认关联。启动检测最长等候约 5 秒，发现窗口后每 500 毫秒检查一次存活状态，至关闭或达到约 8 小时的期限，只有观察到来自该 Edge 程序的新增可见窗口才返回成功。检测无法证明页面已渲染完成，同时新开的其他 Edge 窗口也可能影响判断。

缓存和显式导出都包含项目排期与标签。请把显式导出留在内部工作目录。缓存按页数淘汰，关闭浏览器不会立即删除本地副本。

## 无窗口检查

在仓库根目录的 pwsh 7.7+ 会话中执行以下命令，构建后在带租约的空目录中导出一个 JSON 快照，不启动浏览器。

```powershell
pwsh -NoProfile -File ./pm/build.ps1
if ($LASTEXITCODE) { throw 'PM build failed' }
. ./scripts/guard.ps1
$run = New-BeRunCache
try {
    $out = Join-Path $run.FullName 'board.json'
    Invoke-BeProcess (Resolve-Path ./build/pm/blackengine-PM.exe).Path @('--project',$run.FullName,'--json','--out',$out) 20
    (Get-Content -LiteralPath $out -Raw | ConvertFrom-Json).schema
} finally { Close-BeRunCache $run }
```

窗口启动与缓存淘汰在本轮未做实际运行验证。命令行检查不涉及安装包或真实用户项目。
