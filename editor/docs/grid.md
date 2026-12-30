# 编辑器二维网格

`editor/ui-layout/src/GridLayout.wang` 根据整数像素计算矩形，独立于绘制后端。扩展面板使用等宽卡片，工具栏、属性表和后台仪表盘也可直接声明行列。坐标从传入的左上角向右、向下增长。绘制与命中共享同一组结果，右边和下边不含在矩形内。

## 等宽卡片

在视图初始化时创建一次 `GridLayout.Cards()`，窗口变宽或条目数改变时再调用 `AutoFit`。示例给宽 321 的内容区排布 5 张卡片，最小宽度 100，高度 40，间距 10。 下列导入路径以 `editor/ui-layout/tests/` 下的示例文件为基准。

```wang
import "../src/GridLayout.wang" as GridLayout;
@Version("1")

fn arrange(c:GridLayout.Cards)->bool{
    if(!GridLayout.AutoFit(c,10,20,321,100,40,10,5)){return false;}
    const second=GridLayout.Card(c,1);
    return second.x==120 && second.w==101 && c.columns==3 && c.rows==2 && c.height==90;
}
```

索引从 0 起，按行从左向右排列。列数取可容纳的最多列数，上限为条目数。整行填满内容宽度，余像素按累计边界四舍五入，列宽最多相差 1 像素。末行与首行对齐。外边距由调用者预先扣除。

每个 `Cards` 预分配 256 个矩形。将 `Card` 返回值视为只读引用，下一次排版会复用同一对象。分组布局时，先把坐标复制到视图自己的条目，再排下一组。条目数支持 0 到 256，空组成功且总高度为 0，越界索引返回零矩形。最小宽度和卡片高度至少为 1。宽度不足或总高度超过 65535 时返回 `false`，在 `c.error` 中描述原因，保留上一次成功的结果。

## 声明行列

下面的两行网格把标题横跨两列，第二行左侧留给导航，右侧内容区在 160 到 720 像素之间伸缩。初始化后将 `Box` 存进视图，后续只需重新调用 `GridLayout.Layout`。

```wang
fn configure(b:GridLayout.Box)->bool{
    GridLayout.Padding(b,12,16,12,16);
    if(!GridLayout.Column(b,GridLayout.Px(112)) || !GridLayout.Column(b,GridLayout.Minmax(160,720,1))){return false;}
    if(!GridLayout.Row(b,GridLayout.Px(36)) || !GridLayout.Row(b,GridLayout.Fr(1))){return false;}
    const title=GridLayout.Item("title");
    GridLayout.Place(title,0,0,2,1);
    if(!GridLayout.Add(b,title) || !GridLayout.Add(b,GridLayout.Item("nav"))){return false;}
    return GridLayout.Add(b,GridLayout.Item("content"));
}
```

使用 `const b=GridLayout.Box();` 创建容器，先在所有者内设置 `b.gap=8;`，再调用 `configure(b)`。调用 `GridLayout.Layout(b,x,y,w,h)` 成功后，从 `b.items.Get(i)` 读取 `x/y/w/h` 和 `placedColumn/placedRow`，从 `b.columns`、`b.rows` 读取轨道的 `start/size`。嵌套时可直接用某一条目的矩形排布另一个容器。此 API 提供 CSS Grid 风格的布局子集，不解析 CSS 文本。

| 配置 | 规则 |
|---|---|
| `Padding(b,top,right,bottom,left)` | 内边距。列间距为 `gap`，行间距 `rowGap` 默认 -1，继承 `gap` |
| `Px(n)`、`Percent(points)` | 固定像素或扣除内边距、尚未扣除间距的轴长比例。2500 代表 25%，同轴合计最多 10000。两个 50% 的列再加间距会溢出 |
| `Fr(weight)`、`Minmax(minPx,maxPx,weight)` | 按正整数权重分剩余空间，达到边界后重新分配。全部达到上限时，空白留在末端 |
| `Place(t,col,row,colSpan,rowSpan)` | 起始列、行从 0 算，-1 表示自动。跨度至少为 1。先保留双轴指定的位置，再排单轴指定的条目，最后自动排布，各组保持添加顺序 |
| `b.flow`、`b.dense` | 默认 `"row"`，也可用 `"column"`。默认继续向后查找空位，开启密排时每个自动条目从头找空位 |
| `t.width/height`、`t.minW/minH` | -1 表示自动宽或高，最小尺寸默认 0。跨格尺寸包含内部间距，必要时在满足各轨道约束的前提下移动分界线 |
| `b.justify/align`、`t.justifySelf/alignSelf` | 依次为水平与竖直对齐。支持 `stretch`、`start`、`center`、`end`。默认拉伸自动尺寸，其余模式按声明尺寸与最小尺寸的较大值计算。条目默认 `auto` 继承容器 |
| `t.hidden` | 隐藏后保留声明，不占格。排布成功后矩形清零，放置索引变为 -1 |

每轴必须显式创建 1 到 32 条轨道。每个容器最多 256 项，ID 非空、唯一且长度不超过 128。每条轨道和每个条目只能挂载一次，`GridLayout.Clear(b)` 解除挂载并保留容器样式。请用 API 增删对象，保留内部工作区供重排复用。

两种接口均限制原点在 ±10 亿以内，长度和间距在 0 到 65535 之间。权重范围为 1 到 65535。重叠、无可用格、非法输入或尺寸约束不可满足时，`Layout` 返回 `false` 并设置 `b.error`，不提交任何新轨道坐标或条目矩形。调用者修改的配置不会回滚。成功后错误信息清空。网格不会隐式新增轨道，也不会自动测量文字，调用者可将实测尺寸写入最小宽高。

回归用例在 `editor/ui-layout/tests/GridLayout.test.wang`，包括卡片复用、轨道分配、跨格约束、密排、隐藏、对齐和失败回滚。


`editor/ui-layout` 是独立的纯源码包，使用精确的 `drawlist-v0.2.0` DrawList 子目录标签。`GridPaint.BuildCards` 复用原卡片排版结果，以调用方顺序登记语义 ID 和生成裁剪后的 WGDL/v1 纯色矩形；预算或状态无效时不发布部分帧。它不创建可见窗口、不调用系统输入，也不替换原扩展面板的未验证宿主路径。具体版本、锁和实际验证范围见 [独立包说明](../ui-layout/README.md)。
