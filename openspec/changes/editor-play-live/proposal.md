## Why

单人 Play 需要同时支持编辑器停靠控制、私有资源预览和已信任的本地玩法代码重载，不能把开发加载器带入发行版。

## What Changes

- Windows Live 新增受限制的 Editor Play 启动模式和独立 PID 行。
- 同时保留 P1 存档和本次预览独立的热更缓存。

## Capabilities

### New Capabilities

- `editor-play-live`: 可停靠的本地单人开发会话。

### Modified Capabilities

无。

## Impact

引擎 tools 的 Live、Windows 私有构建与快照胶合；相邻 Editor 负责信任确认、生命周期和停靠。
