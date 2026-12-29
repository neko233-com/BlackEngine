# 工具标签与停靠树

编辑器使用 `editor/src/Docktree.wang` 保存二叉分区。固定窗格是 Scene、Game、Hierarchy、Inspector。工具组名依次是 Dock、Dock1、Dock2、Dock3、Dock4。Dock 始终包含 Project，其余组可以不存在。空组会立即折叠，组号允许跳号。新树的 Dock 按 Project、Console、Performance、Agent、Panels 排列，初始选中 Project。

## 拖拽接入

下面的代码把 Console 单独放到 Scene 下方，再将 Agent 放到 Console 前面。界面可以在按住鼠标期间反复使用同一棵候选树，让拖拽取消或空间不足时的原布局保持完整。

```wang
import "../src/Docktree.wang" as dock;
@Version("1")

fn preview(current:dock.Tree,candidate:dock.Tree,w:int64,h:int64)->bool{
    dock.copy(candidate,current);
    if(!dock.transfer(candidate,"Console","Scene","bottom","")){return false;}
    const tools=dock.owner(candidate,"Console");
    if(!dock.transfer(candidate,"Agent",tools,"tab","Console")){return false;}
    return dock.arrange(candidate,0,56,w,h-84);
}
```

- 初始化时分别调用 `dock.tree()` 创建工作树和候选树。预览可用且用户确认放置后调用 `dock.copy(current,candidate)`。复制会保留选中标签、分割比例和已排布的矩形。两棵树不共享可变对象。
- `transfer(t,tab,target,edge,before)` 的四边取值为 `left`、`right`、`top`、`bottom`，目标可以是任意现存叶，`before` 填空串。组内也可以拆出单个标签。若源组只有一个标签，则移动整组。分离优先复用编号最小的空组。
- `edge` 为 `tab` 时目标必须是工具组。非空 `before` 指定目标组里的标签，移动结果排在该标签之前。空串表示追加到末尾。同组排序采用同一规则。
- 成功操作会选中转移的标签。移走当前标签时，源组选中右邻标签，若无右邻则选中左邻。转移 Project 可能交换组名和树引用，拖动后应重新查询 `owner(t,tab)`。目标无效、锚点无效、位置未变均返回 `false`，保留原树和原选择。
- `move(t,source,target,edge)` 拖动整个叶，支持四边和 `center` 交换。移动成功后与标签转移一样，都需调用 `arrange` 获取新几何。

## 绘制和调整

用 `group(i)` 枚举 0 至 4，按 `count(t,name)` 跳过空组，使用 `tab_at(t,name,i)` 和 `active(t,name)` 获取显示顺序与选中项。不存在的名称或越界索引返回空串，计数返回零。点击标签调用 `activate(t,tab)`，已选中也会返回 `true`。它只改变所在组的选择。

`arrange(t,x,y,w,h)` 接收内容区，工具组最小尺寸为 236×210 像素。最小尺寸放不下时返回 `false`，此时所有 `pane` 与 `seam` 查询均返回空矩形。无效或未占用的组和分隔条也返回空矩形。各矩形由树复用，调用方仅只读访问。

分隔条索引连续，从 0 到 7。前四条始终存在，折叠窗格时可能用最后一条补位。布局改变后需重新进行命中测试。`horizontal(t,i)` 为真表示横缝，调整上下高度。`resize(t,i,dx,dy)` 使用相邻两帧的指针差值，按两侧子树的最小尺寸限制移动。布局、移动和缩放复用预分配的 17 个节点与 5 个标签记录。

## 分隔条与自适应尺寸

在 2 by 3 工作区拖动纵向分隔条，鼠标每次移动都根据按下时的布局重新求解。松手提交一次。按 Esc、失去捕获、窗口尺寸改变或拖回按下位置时，不会增加布局撤销记录。只调整 Hierarchy 与 Project 之间的分隔条时，Scene 和 Inspector 的自动宽度会保留。改变显示器分辨率后，这两列仍按自适应规则计算。

双击同一分隔条可重置尺寸。两次点击须在系统双击间隔内，位置相差不超过 3 像素，按住时移动会按拖拽处理。

- 常规布局只重置该分隔条对应的宽度或高度。
- 2 by 3 按当前左右窗格决定重置范围。Scene 对应视图列宽，Inspector 对应属性列宽，Hierarchy 和 Project 共用中间区域比例。水平分隔条恢复自适应高度。
- 自定义停靠树调用 `balance(t,i)`，把这一处分区的两个子树按 1∶1 分配，保留其他分区的比例。任一子树触及最小尺寸时，实际像素可能不等宽或不等高。

重置沿用布局撤销和重做。已恢复默认值时再次重置不会写文件或消耗历史记录。验证用例见 `editor/tests/Layouts.test.wang`。

## 保存与恢复

`encode(t)` 生成不含冒号和换行的 ASCII 字符串。`decode(t,text)` 在临时树校验完成后才覆盖目标，成功后需要重新排布。

| 格式 | 长度 | 内容 |
| --- | --- | --- |
| 原始 | 33 字节 | 根索引和 4 条分割记录 |
| 扩展 | 44 至 76 字节 | T、5 条标签记录、根索引和 4 至 8 条分割记录 |

只改变默认组的选中项时 `extended(t)` 仍为假，当前页保留在运行中的工作区，旧格式不记录此选择。单独读取 33 字节旧码时默认选中 Project。仅分组或顺序改变会启用扩展格式，恢复默认排列后自动回到旧格式。

每条标签记录由两位数字组成。第一位是组号，第二位是初始标签编号 0 至 4，选中时加 5。记录按组号升序、组内显示顺序写入。每个标签只能出现一次，每个非空组必须恰有一个选中项。

分割记录由 X 或 Y、两个孩子索引、五位十进制比例组成。X 代表左右分割，Y 代表上下分割。比例以十万分之一为单位，允许 00001 至 99999。索引使用 `0123456789ABCDEFG`，0 至 4 沿用旧叶编号，5 至 12 表示分割节点，13 至 16 对应 Dock1 至 Dock4。解码拒绝重复节点、断开或循环的树、缺失的分组、非规范记录和未知字符。

例如 `T05020304165X8650000X2750000X9450000Y0150000Y3D50000` 表示 Console 在 Dock 下方独立成组，Project 与 Console 分别为各自组的选中项。回归用例见 `editor/tests/Docktree.test.wang`。
