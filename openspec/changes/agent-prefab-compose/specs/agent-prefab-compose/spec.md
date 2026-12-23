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
- **THEN** 返回放置计划和 firstId 且不改变文档
#### Scenario: 预览的 ID 已失效
- **WHEN** expectFirstId 与当前下一可用场景 ID 不同
- **THEN** 返回错误和当前 firstId，场景、选择与历史保持原状
#### Scenario: 场景 ID 到达上限
- **WHEN** 一组物件的最后一个 ID 为 9007199254740991
- **THEN** 预览、放置和保存后的读回保留该整数，后续超出上限的放置失败，已放置物件可整组撤销
#### Scenario: 保存路径不可写
- **WHEN** 拼装后调用 editor.save，目标文件写入失败
- **THEN** 返回工具错误，场景、待保存状态及历史保持原状，同批次后续操作仍可运行
#### Scenario: 实例修改和重复应用
- **WHEN** 两个实例共享网格，用户修改一个实例的旋转或覆盖字段
- **THEN** 另一个实例及模板变换保持原值，对同一有效内容重复应用时修改数为零
- **AND** 清空资源引用只释放该实例持有的引用，网格顶点数不变的内容更改也会生效
