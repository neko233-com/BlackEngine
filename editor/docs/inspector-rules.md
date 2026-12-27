# Inspector 项目规则

[注解绘制](desktop-review.md#用注解生成控件)可直接为选中物体定义可编辑字段、分组、滑杆和按钮。在 `Editor/Extensions.wang` 导入 `EditorApi.wang`，用 `@Editor.Inspector` 标记类。如果只需控制已有变换、材质行的名称和权限，使用下面的字段规则。

[项目 Wang 扩展](desktop-review.md#项目-wang-扩展与热重载)用 `@Editor.Inspect` 标记接收 `ui.Request` 的函数，调用 `ui.Field` 输出信息行。顶层 `@Editor.Button` 会生成按钮。也可在 `@Editor.Register` 函数中使用 `ui.Rule("yaw","always","read","Angle","角度","Degrees","度")` 注册下列字段规则。脚本与静态文件中不能重复声明同一字段。保存项目 Wang 脚本即可重载。

在工程根目录创建 `Editor/inspector.beui`，复制下面内容，另存为 **UTF-8 无 BOM**。重新打开工程，单选一个 Scene 节点。展开「舞台布局」可见局部坐标；修改节点启用状态会改变尺寸栏的可见性。角色槽只显示数值，不能在该输入框中修改。

```text
BEINSPECTOR1
transform|always|group|Stage layout|舞台布局|Local coordinates|使用局部坐标
position|always|edit|Origin|原点|-|-
yaw|actor|edit|Rotation|旋转|Degrees|单位为度
scale|active|edit|Size|尺寸|Positive values only|各轴必须为正数
actor|always|read|Slot|角色槽|Assigned by the level team|由关卡组分配
material|always|group|Appearance|外观|-|-
rgb|mesh|edit|Dye|染色|Base color|基础颜色
```

首行固定为 `BEINSPECTOR1`。其余每行七列，依次是 **目标 | 显示条件 | 模式 | 英文名 | 中文名 | 英文提示 | 中文提示**，以半角竖线分隔。不能插入空行、注释、额外空格或制表符。可删除不需要的行，未声明的字段保持原样。

- `transform`、`material` 沿用原可折叠分组，只支持 `always|group`。组名最长 24 字符。
- 字段支持 `position`、`yaw`、`scale`、`actor`、`rgb`。原有的 `yaw` 规则控制整行 XYZ 旋转。模式 `edit` 使用原生校验与撤销，`read` 保留显示，移除直接输入和 Tab 停靠。字段名最长 8 字符。
- 条件：`always` 总是，`active` / `inactive` 看节点自身是否启用（不看祖先），`actor` / `static` 看角色槽是否大于零，`empty` / `mesh` 看是否为空节点。条件只能收窄内置可见范围，不能增加原本不存在的字段。
- 提示最长 32 字符，`-` 不显示。为避免挤压，一千像素以下的客户区高度省略提示。名称或提示过长可能被栏宽截断。属性搜索支持完整中英文别名，别名重名按文件首条匹配；英文忽略大小写。
- 文件最多 4000 字节，1–7 条规则，目标不得重复。支持 LF、CRLF。不接受链接、脚本、表达式或自定义路径。无效时检查器显示错误并整体恢复默认。移除文件后重新打开即可关闭。

**边界**：只改变单选 Scene 检查器，不定义新数据、重排字段或写入玩法。多选沿用内置布局。输入框只读不是对象锁，组件菜单、场景手柄及其他编辑方式仍然可用。设置不代替权限控制。

## 组件显示顺序

清空属性搜索，选择同时显示变换和材质的节点。按住组件标题右侧的六点手柄，拖到另一个组件的标题或手柄。蓝色横线指示插入位置。松开左键后，Tab 和 Shift+Tab 跟随可编辑输入框的显示顺序。折叠和只读规则继续生效。

顺序仅保留在当前窗口，切换选择时沿用，重开窗口后恢复默认。拖动不会修改场景、撤销历史或运行顺序。按 Esc、移出目标后松开、失焦、失去鼠标捕获、窗口尺寸或场景版本变化会取消操作。

变换必须保留。可编辑的材质组件可直接用标题上的「移除」删除，用「添加材质组件」重新添加。移除和添加会改变场景，可按 Ctrl+Z 撤销。

从 BlackEngine 根目录按改动选择无窗口回归。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 unit component_order
pwsh -NoProfile -File ./tools/be.ps1 unit inspector_rules
pwsh -NoProfile -File ./editor/tests/inspector_rules_storage.ps1
```
