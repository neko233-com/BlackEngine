# Proposal

## Why

编辑器目前只能查询最近一秒和累计呈现数，无法区分输入、玩法、绘制准备、驱动提交与呈现阻塞，也不能检查选中帧究竟提交了哪些绘制。离线帧预算探针有自己的回放和同步策略，不能替代真实试玩。

## What Changes

- 为嵌入的 Windows 单人游戏增加有界、进程隔离、只读消费的实时样本。
- 按成功呈现关联单调时间阶段、帧间隔、进程内存、实际批次和提交几何；两后端记录非空粒子批次。
- 不改变游戏逻辑、绘制顺序、输入、存档、独立运行方式、已有窗口协议和离线性能报告。

## Capabilities

### New Capabilities
- `windows-performance-stream`: 嵌入式 Play 的性能采样与帧事件发布。

### Modified Capabilities
无。

## Impact

Windows 宿主生成器（tools/windows/emit-host、emit-wgl、emit-d3d12、emit-recovery 及性能流辅助脚本）、接口锁与传输文档。Editor 独立仓库实现消费、历史与界面。不提供 GPU 时间戳、逐像素追踪或图形命令回放。
