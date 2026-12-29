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

选择器可匹配控件自身，也可限定一层逻辑容器，例如 `#review.panel > .button:focus`。空格与 `>` 都匹配这层容器，不会向上遍历其他祖先。容器与控件各支持 `*` 和一个 ID，两侧合计至多八个类。只有控件一侧支持 `:hover`、`:active`、`:focus`、`:disabled`。每个状态可写成 `:not(:状态)`，例如 `.tab:active:not(:focus):not(:disabled)`。重复或同时要求相反状态会报错。`:not` 不接受列表、类或嵌套选择器。不同选择器可用逗号分组。ID 优先于类与伪类，否定状态与对应肯定状态权重相同。媒体条件只决定规则是否生效，同权重按源码顺序逐属性覆盖。

根变量在匹配当前宽度的所有 `:root` 块中按源码顺序取最后的值，包括在控件规则之后定义的变量。颜色和尺寸不能混用。若变量只在部分宽度定义，在更大范围使用时须给出同类型字面量后备值，例如 `padding: var(--compact, 6px)`。不带后备值时，解析器会验证定义范围是否覆盖整条规则。属性值支持 `#rgb`、`#rrggbb` 和 0 至 1024 的整数像素。

## 分区设置

[工作区示例](../examples/Styles/Editor/theme.css)与[后台示例](../examples/Styles/Editor/admin.css)分别放入项目的 `Editor` 目录。各文件最多 48 KiB，独立加载。编辑器空闲或打开 F8 诊断时会轮询，拖动标签和分隔条期间延迟更新。F8 的“重载主题”可以立即重读。文件为空、超限、不可读或解析失败时，该区域继续使用上次成功的样式。删除文件恢复内置预设。修正为与生效版本完全相同的内容会清除错误，版本号保持不变。

| 文件及容器 | 可设置的控件 |
| --- | --- |
| `theme.css` 的 `#Workspace.tabstrip` 和 `#Dock.tabstrip` | `.tab`，例如 `#Scene.tab:active`。分隔条使用 `#Workspace > .splitter` |
| `#Workspace.workspace` | `.dock-guide` 的 left、right、top、bottom 四个 ID，可设置 `:active` 和 `:disabled`。样式不改变拖动时的目标范围 |
| `#Playbar.toolbar` | `.transport` 下的 `#PlayMode`、`#Pause`、`#Step`，等待同步时附加 `.waiting` |
| `#left.toolbar` 等工具区 | [工具栏示例](../examples/Styles/Editor/toolbar.beui)中的按钮 ID 和 `.tool`，区域名可用 top、left、right、scene、game、inspector |
| `#review.panel` 等 F9 扩展页 | [面板示例](../examples/Panels/Editor/panels.beui)中的 `.metric`、`.caption`、`.section`、`.divider`、`.button.extension` 和 `.button.navigation` |
| `admin.css` 的 `#Overview.dashboard` | 项目总览的 `.button.card`、`.title`、`.hint`、`.detail`，卡片 ID 为 Player、Build、Identification、Editor |

`border-radius` 可传一到四个长度。四值从左上起顺时针排列。两值分别控制两组对角，三值依次控制左上、右上与左下、右下。每项都可引用变量，也可用 `border-top-left-radius` 等单角属性覆盖。半径过大时按同一比例缩小四个角。圆角只改绘制，命中保持矩形。面板 `padding`、`gap` 改变时重新排版，旧点击编号失效，当前焦点保持可见。

## 自定义宿主

加载主题时调用 `css.parse`，检查候选对象的 `ok`。失败时展示 `error` 并保留原对象。即使错误位于当前不生效的分支，整张候选表也会被拒绝。错误中的块编号按合并后的源码中右花括号顺序计数，注释中的括号不计入。

```wang
const candidate=css.parse(css.source("admin")+"\n"+projectCss);
if(candidate.ok){
    css.viewport(candidate,clientWidth);
    board.theme=candidate;
}
```

每个窗口保留自己的 `Sheet` 和可复用的 `Style`。在绘制本帧控件之前设置宽度，初始值为 0。以下示例中 `board.paint` 由 `css.style()` 预先创建。

```wang
css.viewport(board.theme,clientWidth);
css.resolve_in(board.theme,board.paint,"review","panel","Revenue","metric",false,false,false,false);
```

在同一断点区间内更新宽度只写入宽度字段。跨区间时更新已有规则的生效标记和变量值。两种路径都复用解析时生成的对象，绘制不会重新分词或排序。合并后的源码最长 65535 个字符，整表最多 128 个媒体块、256 个根声明块、64 个变量名和 256 个展开后的控件选择器。所有分支和预设共同计数。

## 验证

从仓库根目录用 pwsh 7.7+ 运行。把示例目录换成自己项目的 `Editor` 目录即可检查样式。工具只读该目录下的 `theme.css` 和 `admin.css`，至少提供一份。它使用临时 2D、3D 工程和内置测试扩展，不读取项目脚本、场景或按钮定义。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 preview styles editor/examples/Styles/Editor
pwsh -NoProfile -File ./tools/be.ps1 cui styles editor/examples/Styles/Editor matrix
```

默认客户区为 1920×1080，`matrix` 增加 2560×1440 和 3840×2088。HTML 可切换工作区、项目总览、诊断和面板。每帧保存 PNG、绘制命令及 `.hits.tsv` 命中表。图像来自录制宿主和系统字体，桌面字体、焦点和原生窗口仍需另验。

`cui` 输出 JSON。每个运行的 `styles.unity` 与 `styles.admin` 分别给出文件名、版本号、当前内容摘要 `applied`、观测值 `observed` 和错误。预设的摘要为空字符串。退出码 0 表示通过，1 表示断言失败并保留现场，2 表示输入或运行出错。单测可单独执行

```powershell
. ./scripts/guard.ps1
$wang = Get-Wang
Invoke-BeProcess $wang @('test','editor/tests/Stylesheet.test.wang','-j','1') 120
Invoke-BeProcess $wang @('test','editor/tests/Stylesheet.test.wang','-j','1','--native') 300
```

## 容器查询与网格

项目的 `@media` 读取整个客户区宽度。`@container` 读取编辑器给某个区域分配的矩形。在示例的 F9 面板设计器依次输入宽度 379 和 380，就能看到相邻两种布局。完整示例见 [Panels](../examples/Panels/Editor/theme.css)。

```css
@container panel (max-width: 379px) {
    #review.panel { grid-template-columns: repeat(1, 1fr); gap: 6px 8px; }
}
@container panel (min-width: 380px) and (max-width: 599px) {
    #review.panel { grid-template-columns: repeat(2, 1fr); column-gap: 10px; }
}
@container dashboard (min-height: 390px) {
    #Overview.dashboard { grid-template-columns: repeat(2, 1fr); row-gap: 16px; }
}
```

工作区使用 `theme.css`，项目总览的 `dashboard` 规则放在独立的 `admin.css`。名称区分大小写。省略名称时，规则可匹配任一显式提供尺寸的区域。普通组件仍按选择器、状态和层叠顺序匹配。

| 名称 | 尺寸来源 | 适用对象 |
| --- | --- | --- |
| `panel` | 实际面板或设计器预览外框，含标题和内边距 | 面板、指标、按钮、分隔线和说明 |
| `dashboard` | Project Overview 内容区，含标题和提示 | 总览、卡片、标题、说明 |
| `tabstrip` | 当前标签栏可用宽度，高 32 px | 视口、层级、检查器和工具标签 |
| `toolbar` | 项目工具栏所在区域的可用宽度与行高 | 在该区域注册的工具 |

可用 `min-width`、`max-width`、`min-height`、`max-height`，端点均包含。每项最多出现一次，使用 `and` 连接，阈值为 0 到 999999 的整数像素。两类查询总计最多 128 个，禁止嵌套。容器内部可以读取全局及媒体条件中的变量，不能重定义 `:root`。同一窗口中的面板互不改变变量取值。

`gap` 单值同时设定两轴，双值依次为行距、列距。`row-gap` 和 `column-gap` 可分别覆盖。面板间距上限 36 px，后台卡片上限 32 px。按钮与指标按连续同类型控件分组，每组独立换行。标题与分隔线占整行。

`grid-template-columns` 支持 `none` 恢复自动模式，或 `repeat(N, 1fr)` 指定 1 到 12 条等宽轨道。显式列数保留末行空位。面板按每列至少 142 px 自动减列，空间不足时保留一列。后台按 176 px 和可用高度限制列数，单列使用紧凑行。上下键按实际行与最近列移动。任意 CSS 轨道语法、嵌套查询和浏览器完整层叠模型尚未实现。
