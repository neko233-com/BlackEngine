## Why

Windows 原生游戏的现场问题需要本机可查的生命周期记录，而无限追加、共享用户路径或缓存副作用会破坏长期运行与隔离。

## What Changes

- 加入只记录启动、GPU、热更和退出的轮转日志。按本地日期或 5 MiB 换卷，保留最多七个归档。
- 按应用 ID 和显式账号区分，不依赖在线服务。

## Capabilities

### New Capabilities

- `windows-player-logs`: 本地诊断文件。

### Modified Capabilities

无。

## Impact

Windows 玩家宿主及验收脚本。没有上传、按键记录或编辑器调用。
