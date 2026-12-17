# 工具标签分组与布局保存

自定义停靠树可以同时显示 Scene、Game、Hierarchy、Inspector 和最多五个工具组。工具标签为 Project、Console、Performance、Agent 和 Panels。每个标签只属于一个组，每个非空组有一个活动标签。主组 `Dock` 始终跟随 Project，其余组用 `Dock1` 到 `Dock4` 标识。合并组后编号可能不连续，遍历时要检查全部五个位置。

## 变更和命中

用 [docktree.wang](../src/docktree.wang) 的 `transfer` 把标签拖到面板边缘，或用 `"tab"` 合并到目标组。最后一个参数指定插入点之前的目标标签，空字符串表示追加。边缘拆分时传空字符串。先在候选树上试排，只有新布局能容纳所有面板的最小尺寸时才提交。

```wang
let candidate=docking.tree();
docking.copy(candidate,layout.live_tree(book));
if(docking.transfer(candidate,"Console","Hierarchy","bottom","") &&
   layout.arrange_tree(preview,candidate,width,height)){
    layout.commit_tree(book,candidate);
}
```

此示例适用于已有自定义树的工作区。普通列布局切换到自定义布局前，先用 `docking.seed` 传入当前列顺序和实际宽高。`layout.live_tree(book)` 借用当前行中的树，切换预设、保存尺寸或载入槽位后须重新获取。需要独立快照时使用 `layout.resolve`。使用 `owner` 查标签所在组，`count` 和 `tab_at` 获取组内顺序，`active` 和 `activate` 读取和切换活动标签。

[layouts.wang](../src/layouts.wang) 的 `Plan` 复用所有面板和分隔线矩形。`rect(p,name)` 返回面板范围，`hit(p,x,y)` 返回所命中的面板名。分隔线不属于任何面板，用 `seam(p,x,y)` 命中。以下索引用于自定义树的 `seam_id`、`seam_index` 和 `divider_rect`。

| 索引 | 标识 |
| --- | --- |
| 0 | `ResizeLeft` |
| 1 | `ResizeMiddle` |
| 2 | `ResizeRight` |
| 3 | `ResizeDock` |
| 4 至 7 | `ResizeExtra1` 至 `ResizeExtra4` |

分隔线的方向由树中的实际分割决定。不要从标识推断方向或对应的工具组。普通列布局仍使用 `ResizeBottom`。未使用的面板和分隔线矩形均为零。窗口过小时，`arrange` 和 `arrange_size` 临时显示普通布局，保存的分组和比例不变。恢复足够尺寸后可继续使用原树。

## BEL7 格式

布局保存在当前用户的项目布局偏好中。项目路径参与摘要计算，标签和标题不参与文件名构造。编码器根据当前行和三个保存槽所需的最高版本写入格式。

| 版本 | 最大文件大小 | 内容 |
| --- | ---: | --- |
| BEL1 至 BEL5 | 512 字节 | 原有尺寸、拓扑、列宽比例、标题和列顺序 |
| BEL6 | 640 字节 | 至少一行包含普通停靠树 |
| BEL7 | 1024 字节 | 至少一行包含工具分组或自定义标签顺序 |

BEL7 沿用 BEL6 的六行结构。第一行是版本，随后为当前布局和三个槽位，末行为三个槽位的标题。行间使用 LF，末尾不追加换行。空槽位单独写 `0`。已占用行依次用冒号分隔宽、高、左宽、右宽、底部高度、分栏标志、中间比例、列顺序和树字段。标题使用原有 UTF-8 十六进制编码，每个标题最多 12 个字符。

同一份 BEL7 中，未自定义的行使用树字段 `0`，普通树保留 33 字节编码。扩展树字段仅允许 ASCII 字母、数字和短横线，外层上限 151 字节。当前树编码以 `T` 开头，包含五对组号与标签状态、根节点和 4 至 8 条分隔记录，共 44 至 76 字节。树解码器会检查组内唯一活动标签、标签完整性、有效节点关系及比例范围。只有普通树时写回 BEL6。恢复默认标签顺序并合并所有组后，仅切换活动标签不会单独触发 BEL7。

存储层对 BEL7 的读取、保存和条件替换都校验完整解码与重新编码结果。非法字符、错误版本、无效分组或任一损坏槽位都使整份候选无效。条件替换继续使用原始磁盘快照，其他编辑器已更新快照时拒绝覆盖。

## 验证

在仓库根目录使用 pwsh 7.7+。纯数据测试覆盖 1920×1080、2560×1440 和 3840×2160 下的九个面板、八条分隔线、稀疏组、快照隔离、降版和损坏数据。存储脚本在受管临时目录使用独立用户配置，验证包含四棵完整分组树与三个中文标题的布局，以及并发条件替换。

本机布局纯数据测试在解释器与原生后端均为 33/33 通过。

```powershell
pwsh -NoProfile -File ./editor/tools/test-editor-contract.ps1 -Units -Storage -Matrix
```
