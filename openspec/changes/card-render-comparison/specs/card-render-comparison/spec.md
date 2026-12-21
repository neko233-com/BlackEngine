## ADDED Requirements
### Requirement: 固定素材对照
示例 SHALL 同时生成两组镜头和两组采样的交叉对照图。
#### Scenario: 本机离屏复验
- **WHEN** 在根目录执行示例的原生程序
- **THEN** 输出四格对照图、相同屏幕区域的放大图、逐牌覆盖像素和帧哈希
#### Scenario: 损坏素材
- **WHEN** 导入的 PNG 校验失败
- **THEN** 明确失败，保留已有图集
