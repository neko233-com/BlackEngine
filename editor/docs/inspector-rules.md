# Inspector 项目规则

在工程根目录创建 `Editor/inspector.beui`，复制下面内容，另存为 **UTF-8 无 BOM**。重新打开工程，单选一个 Scene 节点。展开「舞台布局」可见局部坐标；修改节点启用状态会改变尺寸栏的可见性。角色槽只显示数值，不能在该输入框中修改。

```text
BEINSPECTOR1
transform|always|group|Stage layout|舞台布局|Local coordinates|使用局部坐标
position|always|edit|Origin|原点|-|-
yaw|actor|edit|Heading|朝向|Radians|单位为弧度
scale|active|edit|Size|尺寸|Positive values only|各轴必须为正数
actor|always|read|Slot|角色槽|Assigned by the level team|由关卡组分配
material|always|group|Appearance|外观|-|-
rgb|mesh|edit|Dye|染色|Base color|基础颜色
```

首行固定为 `BEINSPECTOR1`。其余每行七列，依次是 **目标 | 显示条件 | 模式 | 英文名 | 中文名 | 英文提示 | 中文提示**，以半角竖线分隔。不能插入空行、注释、额外空格或制表符。可删除不需要的行，未声明的字段保持原样。

- `transform`、`material` 沿用原可折叠分组，只支持 `always|group`。组名最长 24 字符。
- 字段支持 `position`、`yaw`、`scale`、`actor`、`rgb`。模式 `edit` 使用原生校验与撤销；`read` 保留显示，移除直接输入和 Tab 停靠。字段名最长 8 字符。
- 条件：`always` 总是，`active` / `inactive` 看节点自身是否启用（不看祖先），`actor` / `static` 看角色槽是否大于零，`empty` / `mesh` 看是否为空节点。条件只能收窄内置可见范围，不能增加原本不存在的字段。
- 提示最长 32 字符，`-` 不显示。为避免挤压，一千像素以下的客户区高度省略提示。名称或提示过长可能被栏宽截断。属性搜索支持完整中英文别名，别名重名按文件首条匹配；英文忽略大小写。
- 文件最多 4000 字节，1–7 条规则，目标不得重复。支持 LF、CRLF。不接受链接、脚本、表达式或自定义路径。无效时检查器显示错误并整体恢复默认。移除文件后重新打开即可关闭。

**边界**：只改变单选 Scene 检查器，不定义新数据、重排字段或写入玩法。多选沿用内置布局。输入框只读不是对象锁，组件菜单、场景手柄及其他编辑方式仍然可用。设置不代替权限控制。

从 Editor 仓库运行无窗口回归：

```powershell
../wang/target/release/wang.exe test tests/inspector_rules.test.wang -j 1
../wang/target/release/wang.exe test tests/inspector_rules.test.wang -j 1 --native
pwsh -NoProfile -File tests/inspector_rules_storage.ps1
```
