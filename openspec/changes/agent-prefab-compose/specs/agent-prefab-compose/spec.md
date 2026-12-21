## ADDED Requirements
### Requirement: 原子拼装
Agent CLI SHALL 预检整组 GameObject，按输入顺序实例化并返回局部到现场 ID 的映射。
#### Scenario: 编辑场景
- **WHEN** 调用 editor.prefab.compose 放置多个物件并撤销、重做
- **THEN** 整组只占一条历史，顺序、选择与变换可恢复
#### Scenario: 输入错误
- **WHEN** 存在重复局部 ID、未知字段、非法网格或无效变换
- **THEN** 返回错误且场景、选择、历史不变
#### Scenario: 预检
- **WHEN** dryRun 为 true
- **THEN** 返回放置计划且不改变文档
