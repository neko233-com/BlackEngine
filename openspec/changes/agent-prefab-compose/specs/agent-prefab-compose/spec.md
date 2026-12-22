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
#### Scenario: 实例修改和重复应用
- **WHEN** 两个实例共享网格，用户修改一个实例的旋转或覆盖字段
- **THEN** 另一个实例及模板变换保持原值，对同一有效内容重复应用时修改数为零
- **AND** 清空资源引用只释放该实例持有的引用，网格顶点数不变的内容更改也会生效
