# 用变量复用项目主题

将[样例主题](../examples/Styles/Editor/theme.css)的内容合入项目的 `Editor/theme.css`。已有主题请保留原文件，检查同名变量和选择器的顺序。工作区把项目样式追加在 `unity` 预设之后，文件上限为 48 KiB。项目总览独立读取 [Editor/admin.css](../examples/Styles/Editor/admin.css)，变量互不覆盖。可在 F8 检查当前版本，详见[分区设置和回放](responsive-theme.md#分区设置)。

样例在客户区宽度 1920px 时使用 11px 圆角、7px 间距，2560px 起改用 14px 圆角、9px 间距。焦点标签和扩展按钮悬停时有 2px 边线。表单控件的可点击区域仍由宿主布局决定。扩展用 `css.resolve` 读取通用规则，或用 `css.resolve_in` 同时匹配容器与控件。

给样例追加以下设置即可更换主色、焦点边线和扩展面板指标卡。颜色变量可以写在引用它的规则后面。

```css
:root {
    --project-brand: #225da7;
    --project-ring: #72bdff;
    --card-line: var(--project-ring);
}
@media (min-width: 2560px) {
    :root { --card-space: 14px; }
}
```

## 如何取值

- 同一宽度下，每个名称取源码中最后一条生效的根声明。`--accent: var(--action)` 会跟随 `--action` 的后续覆盖。同一个 `:root` 块内不能重复声明同名变量。
- `var(--wide, var(--normal, 8px))` 依次选取当前宽度可用的值。黑色 `#000` 和长度 `0` 都是有效值。根变量与控件属性均可使用此语法。若所有候选都缺失且没有字面回退，解析失败。
- 颜色用 `#rgb` 或 `#rrggbb`，长度用 0 到 1024 的整数像素，零可以省略单位。整个样式表中每个变量只有一种类型。回退值与主值须同类型，即使某个回退当前用不到。
- 生效的根声明之间不能循环引用，回退中的引用也算。不要写 `--round: var(--round, 10px)`。改用独立的 `--corner` 变量。互斥媒体区间可使用不同的引用方向。
- 预设和项目合计最多 64 个变量名。单个值可嵌套 16 层 `var()`。仅支持整项替换，不支持拼接单位、`calc()`、局部变量和选择器继承。媒体语法及选择器见[响应式主题](responsive-theme.md)。

## 诊断与验证

`css.parse` 检查所有媒体区间。循环或缺失诊断给出变量名、触发区间的起始宽度和规则块编号。类型错误指出相关声明。块号从 1 开始，按合并后源码中的右花括号计数，忽略注释。工作区在候选主题无效时保留上次成功加载的主题，修正文件并保存即可重新解析。

自定义宿主应先判断 `sheet.ok`，再替换旧对象。每帧绘制前调用 `css.viewport(sheet, clientWidth)`。同一媒体区间内只更新宽度，跨区间时复用已解析的引用索引。各控件继续共用一个可复写的 `css.style()`。

从仓库根目录用 pwsh 7.7+ 运行解释器和原生回归。用例覆盖两套预设、别名链、回退、边界和错误诊断，未涉及窗口像素验收。

```powershell
. ./scripts/guard.ps1
$wang = Get-Wang
Invoke-BeProcess $wang @('test','editor/tests/Stylesheet.test.wang','-j','1') 120
Invoke-BeProcess $wang @('test','editor/tests/Stylesheet.test.wang','-j','1','--native') 300
```
