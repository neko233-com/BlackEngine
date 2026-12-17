# F9 面板设计器的项目存储

[panel_storage.wang](../src/panel_storage.wang) 只读写项目根目录下的 `Editor/panels.beui`。面板名称、控件 ID 和内容都不能指定路径。文档为无 BOM 的严格 UTF-8，最大 65536 字节。读取和写入都经过 [panel_manifest.parse](../src/panel_manifest.wang) 校验。存储层保留双语标题、制表符、LF 或 CRLF 以及末尾换行。

## 读取和保存

`read(root)` 和 `save(root,expected,text)` 都返回 `Snapshot`。

| 情况 | `ok` | `missing` | `text` 与 `error` |
| --- | --- | --- | --- |
| 已读取或保存 | 真 | 假 | 完整原文，错误为空 |
| 读取时缺少 Editor 目录或清单 | 真 | 真 | 原文和错误均为空 |
| 文档损坏、路径不安全、访问失败或内容冲突 | 假 | 假 | 原文为空，错误包含原因 |

宿主用 `read` 返回的原文作为编辑基线。文件不存在时可以显示内置模板，但仍将空字符串作为基线。读取、打开设计器及校验失败都不会创建目录。只有显式保存有效的新清单时才会按需创建 `Editor`。

```wang
// In editor/src/, import "panel_storage.wang" as storage.
let baseline=storage.read(root);
if(baseline.ok){
    let saved=storage.save(root,baseline.text,draft);
    if(saved.ok){baseline.text=saved.text;baseline.missing=false;}
    else{Io.Println(saved.error);}
}
```

实际编辑期间应在打开文档时保存基线，点击保存时沿用该基线。不要在保存前重新读取文件作为新的 `expected`。首次创建要求 `expected` 为空，禁止覆盖已存在的文件。更新要求磁盘原文与 `expected` 完全一致，即使只有换行格式不同也会报告冲突。若内容未变，不重写文件。失败后保留当前草稿，让用户重新加载或比较外部版本。

## 写入与并发边界

Windows 宿主要求现有项目的绝对盘符路径。访问期间持有目标路径对应的本机互斥锁，并逐层打开目录句柄，核对最终路径和属性。拒绝重解析点、多硬链接文件、空文件、非法编码、超限内容以及不能读取的文件。损坏文件不会被当作新建目标。

保存时在目标目录独占新建随机名称的临时文件，核对写入字节数并刷盘。更新已有文档时，再次打开原文件，限制其他写入和删除，核对原文与链接数。通过校验后使用临时文件的原句柄执行[同目录重命名](https://learn.microsoft.com/en-us/windows/win32/api/winbase/ns-winbase-file_rename_info)。提交失败时只向该临时句柄请求删除，不截断原文件，也不按文件名扫描或删除其他草稿。

同一 Windows 会话内使用相同互斥锁的编辑器会串行保存。采用常规重命名时，[目标文件的读取句柄需要先关闭](https://learn.microsoft.com/en-us/windows-hardware/drivers/ddi/ntifs/ns-ntifs-_file_rename_information)。外部工具若不使用该锁，仍可能在最后一次比对完成、旧句柄关闭后与重命名之间改写目标。原子替换不能保证跨任意外部写入者的原子比较并交换。

## 受管验证

仓库根目录使用 pwsh 7.7+ 运行

```powershell
pwsh -NoProfile -File ./editor/tools/test-editor-contract.ps1 -Storage
```

[无界面探针](../tests/panel_storage.wang) 由脚本编译到独立的受管临时目录，测试工程目录由脚本创建。首次运行验证缺文件读取、首次保存、双语内容、65536 字节边界、过期基线、文件被占用时回滚及释放后重试。另五次分别传入损坏清单、超限文件、非法 UTF-8、硬链接和目录联接，检查读写都被拒绝，文件哈希保持不变。此命令不依赖用户工程或安装包。
