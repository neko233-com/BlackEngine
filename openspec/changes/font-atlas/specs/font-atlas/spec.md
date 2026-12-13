## ADDED Requirements

### Requirement: Baked bitmap font runtime
王语言模块 SHALL 校验 BEF1 元数据和灰度行，为中英文生成一致的测量、字形位置、UV 并支持软件图像混合。

#### Scenario: Mixed text
- **WHEN** 字符串包含中英文、空格、未烘焙字符和换行
- **THEN** 保留 advance，缺字按 ? 排版，测量与绘制一致

#### Scenario: Invalid input
- **WHEN** 字形超界、字形重复、缺失回退或十六进制内容不合法
- **THEN** 返回无效字体且不产生绘制
