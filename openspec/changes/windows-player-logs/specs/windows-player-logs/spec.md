## ADDED Requirements

### Requirement: Bounded diagnostic logs
Windows 原生 Player SHALL 隔离应用和账号日志，超过 5 MiB 或本地日期改变前换卷，最多保留七个历史卷。

#### Scenario: Preserve recent launches
- **WHEN** 当前卷已满或写入日期不再是今天
- **THEN** 新事件写入新卷，旧卷按顺序保留，新旧账号互不影响

#### Scenario: Unavailable log
- **WHEN** 日志锁冲突或目标无效
- **THEN** 游戏继续运行，不改写用户其他文件
