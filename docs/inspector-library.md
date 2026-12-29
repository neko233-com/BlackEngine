# Wang Inspector 规则与虚拟选择器

[inspector_library.wang](../src/editor/inspector_library.wang) 提供可嵌入的字段元数据、输入验证、条件规则、按钮令牌和可搜索列表。它只处理模型和交互状态，不依赖特定窗口、GPU 或桌面应用。不是 Odin 插件，不会反射加载任意用户代码，也不替代场景编辑器的保存、冲突处理和撤销栈。

## 只声明需要的字段

从引擎根目录运行 [settings.wang](../examples/inspector/settings.wang)。下例中的 `ui` 是导入的 `inspector_library.wang`：

```wang
const page = ui.inspector_new();
Assert(ui.inspector_add(page, ui.field_new("custom", "自定义", "bool", "false")));
const width = ui.number_field("width", "宽度", "int", "1920", 240.0, 8192.0);
width.group = "显示";
width.widget = "slider";
width.visible_by = "custom";
width.visible_value = "true";
Assert(ui.inspector_add(page, width));
Assert(ui.inspector_write(page, "custom", "true"));
Assert(ui.inspector_write(page, "width", "1080"));
```

- 字段按添加顺序放入 `page.fields`。通过稳定的 `id` 对接文件字段或编辑命令；`group`、`label`、`hint`、`widget` 仅提示宿主如何分组、显示、绘制。注册前配置，注册后不要直接改写描述符、值表或能力表。
- 先声明控制字段，再为后续字段设 `visible_by / visible_value`、`enabled_by / enabled_value`。控制值按字符串精确相等判断，前者可链式隐藏，后者要求控制字段可见且值匹配。`editable = false` 禁止提交。引用未知 ID、按钮、自引用和无效预期值在注册时拒绝。
- 宿主先调用 `inspector_visible` 和 `inspector_enabled` 决定布局，再用 `inspector_validate(page,id,draft)` 实时检查草稿。验证通过返回空字符串，失败返回原因；它不授予写权限。`inspector_write` 会重新检查权限和值，仅成功更新已提交值。失败时查看 `page.error`，旧值由 `inspector_read` 读取。未知 ID 读取为空；写入或执行被拒绝。

| 类型 | 接受值 |
|---|---|
| `text` | 原始字符串；设置 `required=true` 时拒绝全空白 |
| `bool` | 仅 `true` / `false` |
| `int`、`float` | 十进制定点写法，可带负号；浮点小数点前后都要有数字。整数、小数部分各最多 15 位；不接收指数、NaN 或 Infinity。含两端的范围用 float64 比较，不适合精确金额 |
| `rgb` | 六位十六进制，不带 # |
| `choice` | 仅能选 `f.options` 中的值，选项不可重复或全空白 |
| `button` | 不接受文本写入，只解析白名单令牌 |

为任意值字段配置一个实现 `ui.ValueRule` 的 Wang 对象，可在内置检查后执行项目验证。验证函数应纯粹、快速，不写入状态；多条校验可组合进同一个实现。

```wang
class LocalName implements ui.ValueRule {
    fn validate(value: string) -> string {
        if (value.Contains("/")) { return "请仅输入名称"; }
        return "";
    }
}
// 注册前：
const name = ui.field_new("name", "名称", "text", "样例");
name.required = true;
name.rule = new LocalName {};
```

只有可信宿主调用 `inspector_allow(page,"preview.open")` 授权具体动作，再用 `button_field("open","预览","preview.open")` 注册按钮。触发时 `inspector_action(page,"open")` 再次校验可见性、可用性和名单。仅当结果严格等于宿主支持的令牌时显式分支调用功能；空字符串表示拒绝。**不把动作字符串当作命令、路径或脚本执行**。这是数据层约束，不能隔离已获执行权限的恶意 Wang 代码。

## 搜索与滚动

[devices.wang](../examples/inspector/devices.wang) 直接加载 `templates/devices.json`，把品牌、类别、年份作为关键词。一个标签可关联多个关键词，也可以使用同一控件搜索字段名与分组。

```wang
const p = ui.picker_new(0.0, 0.0, 320.0, 144.0, 24.0);
Assert(ui.picker_add(p, "pad-1", "平板 1", "tablet 2026"));
Assert(ui.picker_filter(p, "平板 2026") == 1);
Assert(ui.picker_select(p, "pad-1"));
```

1. 稳定 ID 长 1–96 个 ASCII 字符，允许字母、数字、下划线，内部还可用点号和连字符； ID 区分大小写。标签和关键词可以使用中文。重复 ID 不插入。
2. 查询去首尾空白，用空格分词，在 ID、标签和关键词内取所有词都命中的项。使用 `ToLower`，跨后端保证 ASCII 大小写匹配；不承诺语种专用大小写折叠。结果保留原顺序。`picker_count` 是命中数，`picker_id`、`picker_label` 使用命中集的零基索引，越界返回空字符串。
3. `p.selected` 保存 ID 而非行号。过滤和滚动不会改变选择；命中集可以暂时不包含它。程序调用 `picker_select` 时，若要选的 ID 被过滤掉，先清除过滤条件，再尽量居中到目标；不存在的 ID 返回 false 且不改变状态。
4. `picker_scroll(p,px)` 是绝对像素偏移。渲染调用 `virtual_list.vl_draw(p.list,batch)`，由调用者设置视口裁剪并统一 flush。宿主若要标识选中行，比较 `picker_id(p,row.index)` 与 `p.selected`。不要为所有选项创建 UI 控件。修改整批来源时新建选择器，再按保存的 ID 恢复。
5. ID 开放寻址索引按需扩容，筛选复用命中索引数组；数据量为 O(n)，查询扫描数据行，固定行高下控件池仅与可见窗口有关。不保证每次字符串查询零分配。

## 复验

```powershell
. ./tools/wang.ps1
$w = Get-Wang
& $w test tests/inspector_library.test.wang -j 1
& $w test tests/inspector_library.test.wang -j 1 --native
& $w run examples/inspector/settings.wang
& $w run examples/inspector/devices.wang
```

本机 Windows x64 解释器及原生测试均通过。10,000 条数据、100 像素高视口、20 像素行高，完整显示 5 行，部分滚动时 6 行，筛选和程序定位后池不超过 6 行。实测设备示例读取 66 条，查询 `Xiaomi tablet` 命中 4 条。两个示例的 Cranelift 与解释器输出一致。桌面 Editor 有自己的界面实现，此处没有声称它已绑定该库。
