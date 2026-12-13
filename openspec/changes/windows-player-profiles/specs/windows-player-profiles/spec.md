## ADDED Requirements

### Requirement: Isolated local profiles
Windows 原生项目 Player SHALL 支持 `--player-id p1|p2 --profile-root <existing-local-dir>`，隔离同一应用的状态与热更缓存，标题标明账号，旧无参模式保持原行为。

#### Scenario: Two concurrent accounts
- **WHEN** 同一程序同时启动 p1、p2 并各自操作后分别关闭
- **THEN** 每个账号重启恢复自己的会话，关闭一个不终止另一个

#### Scenario: Failed startup
- **WHEN** 账号非法、目录越界、同账号被占用、存档损坏或不兼容
- **THEN** 启动失败且不覆盖存档

### Requirement: Capability check
预览构建 SHALL 输出同目录 Game.profiles，绑定应用 ID 和 Game.exe SHA256。

#### Scenario: Stale preview
- **WHEN** 标记不存在或校验不匹配
- **THEN** 能力检查失败并要求重新构建
