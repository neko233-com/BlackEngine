# 编辑器本机诊断日志

界面 Console 的文本、过滤器与折叠状态**不是日志来源**。文件只保留固定事件名、本机时间和进程号，不含命令行、项目路径、文件内容、任意控制台文本或用户身份；不上传。示例：

```text
2026-12-12 22:41:54 pid=51532 event=open
```

- 写入入口：`journal.record(projectRoot,event) -> bool`。允许 open、close、save、build、play、live、stop、reload、duo、toolbar、import、info、warning、error。是否记录取决于实际接入点，不表示操作一定成功。事件不属于列表直接拒绝。
- `%LOCALAPPDATA%\BlackEngine\Editor\logs\editor.log`，归档 editor.1.log（最新）至 editor.7.log（最旧）。追加后将超过 5 MiB 或上次写入日期不在本地今天时先换卷；不按固定每隔 24 小时，不靠后台任务。
- 仅现存、受信任的固定盘根。写入前逐段检查目录并持有不允许删除的句柄。与项目目录比较卷和文件对象标识，拒绝在当前工程内写入。拒绝重解析路径、链接文件，采用独占 writer.lock 保护一次追加和换卷。锁文件可保留，进程退出自动释放锁；争用不等待。不可写、路径不合规或并发占用时返回 false，UI 可继续工作；不承诺记录每个事件，非事务审计系统。
- Windows x64 AOT 已测。其他系统未实测。诊断目录应只允许当前受信任开发账号写入；文件摘要、任意本地用户身份验证不在此协议内。

```powershell
../wang/target/release/wang.exe test tests/journal.test.wang -j 1 -v
../wang/target/release/wang.exe test tests/journal.test.wang -j 1 -v --native
pwsh -NoProfile -File tests/journal.ps1
```

本机验收：白名单解释器与 native 各通过 1 项；隔离目录中实际写满 5,242,880 字节，校验换卷前后内容哈希。调整上次写入时间模拟 9 次跨日，保留 7 个归档并验证顺序。文件锁、硬链接、目录联接、当前项目及后代均拒绝；同时启动 12 个原生进程验证每个成功追加有且仅有一行。证据见 `build/journal-edf875232c3841139e9eef877083f9b9/`。
