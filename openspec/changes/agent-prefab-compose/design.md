## Context
沿用 EditorState、Prefab 和 History。CLI 的 batch 共用同一状态，跨进程通过现有场景存取。
## Goals / Non-Goals
目标是原子放置一组有局部 Transform 的基本网格。实例展开为普通实体，不维护外部资产链接。
## Decisions
在临时 Prefab 上完成字段和范围检查，再按输入顺序实例化。历史条目保留新增区间，撤销和重做倒序转移对象并交换选择。预检不分配现场 ID，不触碰历史。工具不执行代码或读写路径。
## Risks / Trade-offs
限制单次物件数。仅编辑模式。模板名和物件名须能往返文本场景。
