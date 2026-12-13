## Why

同一项目的两个本机测试窗口需要可核对的身份、互不影响的进度及缓存，旧 Player 忽略参数时不能误报双开。

## What Changes

- Windows GPU 工程 Player 提供显式 p1/p2 档案，单写锁、原子存档与独立缓存。
- 预览发布能力标记及校验脚本；保留无参和普通预览启动。

## Capabilities

### New Capabilities

- `windows-player-profiles`: 本地双账号实例。

### Modified Capabilities

无。

## Impact

限 Windows 原生工程宿主、预览打包、探针和文档；不改变发行签名或引入网络账号。
