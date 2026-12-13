## Context

原生 Player 的账号能力同时启用编辑器控制。旧流程在打开账号时切换进程 LOCALAPPDATA，不能直接复用于 Live。

## Goals / Non-Goals

仅可信单人会话组合代码监听与资源更新；不扩展远程更新、联机和发布路径。

## Decisions

- 引擎车道独占 tools、接口和文档；相邻 Editor 显式授权、校验进程及停靠。只在 Windows 新建私有 Player 上传递 EditorPlay。
- LivePlayer 保留会话 LOCALAPPDATA，原用户目录只用于 P1 账号锁和存档。隐藏启动，PID 独立成行。
- 传输快照按布局摘要，存档按当前代暂存的完整项目源码摘要。DLL 使用自己的快照函数；不跨运行库访问 Wang 对象。

## Risks / Trade-offs

兼容的逻辑修改可以在进程内切换；源码不同的旧二进制仍拒绝读取新档。强制终止不能保证写档。PID 不是信任依据。
