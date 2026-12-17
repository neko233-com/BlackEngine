## ADDED Requirements

### Requirement: Safe asset browsing
编辑器 SHALL 按需列出受限项目目录，支持当前目录搜索、滚动、只读脚本及 JSON 内容预览；只有 assets 内通过 PNG 头部和大小检查的文件能返回导入相对路径，解码仍由导入器验证。

#### Scenario: Click an asset
- **WHEN** 用户点击子目录中的 PNG 文件
- **THEN** 返回规范 assets/ 相对路径，不执行工程脚本或直接修改文件

#### Scenario: Navigate and search
- **WHEN** 用户滚动大型目录或输入搜索词
- **THEN** 只绘制窗口内匹配项目，并允许返回受限父目录

#### Scenario: Refuse a linked or oversized file
- **WHEN** 当前文件或路径不满足链接和大小限制
- **THEN** 不返回导入路径且不展现未获准的内容

### Requirement: Incremental disk usage
控件 SHALL 在右侧显示绿色、深底、右对齐的文件大小和目录递归逻辑大小。扫描分步执行，刷新已变更数据，跳过链接并标明不完整结果。

#### Scenario: Background refresh
- **WHEN** 用户停留在目录内且子目录文件内容更新
- **THEN** 通过有预算的增量扫描重新统计，下一轮更新命中项而不阻塞整棵目录遍历

### Requirement: Unicode search editing
The Project search field SHALL own selection, deletion and local undo while editing. The field SHALL use Unicode scalar offsets and consume only complete printable single-line input.

#### Scenario: Replace a selected suffix
- **WHEN** a user selects a suffix containing an emoji and replaces it with an asset name
- **THEN** filtering uses the new query and a single undo restores the original suffix and selection
- **AND** changing only the selection does not restart the metadata scan

#### Scenario: Interrupt a pointer selection
- **WHEN** the pointer capture is lost, the window changes size or Escape interrupts the drag
- **THEN** the previous selection returns and the workspace releases its drag samples
- **AND** the asset contents and scene undo stack remain unchanged
