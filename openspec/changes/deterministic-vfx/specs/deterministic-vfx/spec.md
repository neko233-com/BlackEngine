## ADDED Requirements

### Requirement: Reproducible particle simulation
系统 SHALL 提供纯 Wang VfxHelper，默认 3D，Canvas 只改变绘制；相同初值与命令必须在不同展示帧率、到达顺序和回放中保持相同帧哈希。

#### Scenario: Replay with buffered input
- **WHEN** 两端按不同顺序提交相同 tick 事件并按不同步幅推进至同一 tick
- **THEN** 粒子存活数和帧哈希相同，切换空间不改变模拟

#### Scenario: Rollback
- **WHEN** 保存包含未来事件的快照、推进后恢复再重演
- **THEN** 哈希相同，错误快照被原子拒绝且不改变原状态
