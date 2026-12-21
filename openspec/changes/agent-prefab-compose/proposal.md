## Why
Agent 逐个创建立方体时无法原子校验或整组撤销，重复拼装手牌时难以稳定定位对象。
## What Changes
增加 editor.prefab.compose，以局部 ID 建立 Prefab 并一次放入当前编辑场景。支持预检和 ID 映射。
## Capabilities
### New Capabilities
- `agent-prefab-compose` 从数据拼装多物件 Prefab。
## Impact
EditorTools、Editor、History、CLI 验收与接口契约。
