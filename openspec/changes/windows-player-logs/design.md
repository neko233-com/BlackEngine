## Context

工程 Player 同时支持安装、预览、本机双账号。更新缓存被签名测试逐字节核对。

## Goals / Non-Goals

本地有限日志；不采集用户身份、命令行、文件路径和游戏内容。不对每帧写盘，不替代崩溃转储。

## Decisions

- 使用玩家当前 LOCALAPPDATA，在 BlackEngine/Games/<id>/logs 写入；不改变 BEP1 缓存和用户全局环境。
- 追加前检查卷长与本地最后写入日期，当前 player.log；player.1.log 最新，player.7.log 最旧。失败时跳过，不能使游戏崩溃。
- 固定消息标签和有限 GPU 字符串。进程内使用 Win32 文件操作，目录拒绝重解析点，写入者互斥。

## Risks / Trade-offs

文件被占用、权限不足或无效目录可能丢弃该次记录；不保证系统崩溃导致的尾行完整性。
