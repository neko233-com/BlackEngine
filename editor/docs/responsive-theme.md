# 按客户区宽度切换编辑器主题

工作区会把项目的 `Editor/theme.css` 追加到 Unity 风格预设后解析。主题文件最多 48 KiB。下面的示例在较窄窗口缩小内边距，在常见桌面宽度调整圆角，并给可操作按钮添加悬停边线。

```css
:root {
    --round: 12px;
    --space: 8px;
}
@media (max-width: 1199px) {
    :root { --space: 4px; }
    .metric, .tab { border-radius: 6px; }
}
@media (min-width: 1200px) and (max-width: 1919px) {
    :root { --round: 10px; }
    .metric { margin: 3px; }
}
.button:hover:not(:disabled) {
    border-color: var(--focus);
    border-width: 1px;
}
```

宽度单位为客户区像素，两个端点均包含在范围内。拖动单个停靠面板的边界不会改变客户区宽度。规则可跨行，支持 `/* ... */` 注释。允许单个 `min-width`、单个 `max-width`，或两者用 `and` 连接，先后顺序不限。阈值为 0 至 999999 的整数像素，零可省略单位。不接受嵌套查询、重复条件、空范围、百分比或媒体类型列表。

## 预设与扩展

`css.source("unity")` 和 `css.source("admin")` 都提供下列约定，扩展可以复用相同类名。

| 类名 | 默认样式 |
| --- | --- |
| `.metric` | 按钮底色、正文色、1px 边线，圆角和内边距跟随 `--round`、`--space` |
| `.section` | 标题使用 `--focus` |
| `.panel` | 面板底色 `--panel` 和正文色 `--ink` |
| `.label` | 正文色 `--ink` |
| `.tab`、`.button`、`.button.primary` | 标签、按钮和主操作，支持交互状态 |

选择器按控件自身匹配。支持 `*`、一个 ID、至多八个类和 `:hover`、`:active`、`:focus`、`:disabled`。每个状态可写成 `:not(:状态)`，例如 `.tab:active:not(:focus):not(:disabled)`。重复或同时要求相反状态会报错。`:not` 不接受列表、类或嵌套选择器。不同选择器可用逗号分组。ID 优先于类与伪类，否定状态与对应肯定状态权重相同。媒体条件只决定规则是否生效，同权重按源码顺序逐属性覆盖。

根变量在匹配当前宽度的所有 `:root` 块中按源码顺序取最后的值，包括在控件规则之后定义的变量。颜色和尺寸不能混用。若变量只在部分宽度定义，在更大范围使用时须给出同类型字面量后备值，例如 `padding: var(--compact, 6px)`。不带后备值时，解析器会验证定义范围是否覆盖整条规则。属性值支持 `#rgb`、`#rrggbb` 和 0 至 1024 的整数像素。

## 自定义宿主

加载主题时调用 `css.parse`，检查候选对象的 `ok`。失败时展示 `error` 并保留原对象。即使错误位于当前不生效的分支，整张候选表也会被拒绝。错误中的块编号按合并后的源码中右花括号顺序计数，注释中的括号不计入。

```wang
let candidate=css.parse(css.source("admin")+"\n"+projectCss);
if(candidate.ok){
    css.viewport(candidate,clientWidth);
    board.theme=candidate;
}
```

每个窗口保留自己的 `Sheet` 和可复用的 `Style`。在绘制本帧控件之前设置宽度，初始值为 0。以下示例中 `board.paint` 由 `css.style()` 预先创建。

```wang
css.viewport(board.theme,clientWidth);
css.resolve(board.theme,board.paint,"Revenue","metric",false,false,false,false);
```

在同一断点区间内更新宽度只写入宽度字段。跨区间时更新已有规则的生效标记和变量值。两种路径都复用解析时生成的对象，绘制不会重新分词或排序。合并后的源码最长 65535 个字符，整表最多 128 个媒体块、256 个根声明块、64 个变量名和 256 个展开后的控件选择器。所有分支和预设共同计数。

## 验证

从仓库根目录用 pwsh 7.7+ 运行

```powershell
. ./scripts/guard.ps1
$wang = Get-Wang
Invoke-BeProcess $wang @('test','editor/tests/stylesheet.test.wang','-j','1') 120
Invoke-BeProcess $wang @('test','editor/tests/stylesheet.test.wang','-j','1','--native') 300
```
