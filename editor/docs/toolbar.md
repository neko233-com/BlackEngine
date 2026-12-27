# 项目工具栏

编辑器只提供布局、菜单及一次性授权。按钮和业务逻辑属于各自的项目；没有 `Editor/toolbar.beui` 时不显示任何项目按钮，也不预留按钮位。删除清单即可撤下该项目的所有按钮。修改的是项目副本，不是编辑器源码。

## 使用

将 [范例目录](../examples/Editor) 复制到**可信工程**根目录，保留它的独立 `wang.toml`。本版 Windows MSI 也附带相同的四份源码，在安装目录的 `Sources/BlackEngine-Editor/examples/Editor/`，不会自动复制进项目。已有 Editor 目录时手动合并，不要覆盖业务工具；旧版 [ToolbarApi.wang](../examples/Editor/ToolbarApi.wang) 需要合并 `Place`、`Dropdown`、`Item`。引擎侧也需要支持 [分组注册](../../BlackEngine/docs/projects.md) 的版本。

下例是项目里的 `Editor/Toolbar.wang`，给播放键左侧添加一个审查菜单，右侧放独立的设备按钮。没有 Editor 脚本时不需要占位代码。

```wang
import "ToolbarApi.wang" as ui;

fn main(){
    ui.Dropdown("review","green","Review","画面审查","left");
    ui.Item("review","locate","blue","Find","Find object","查找对象");
    ui.Item("review","scene","green","Scene","Scene view","场景视图");
    ui.Item("review","report","gold","Run","Shot checklist","镜头检查清单");
    ui.Place("mobile","blue","Devices","Devices","设备","right");
}
```

1. 在 **Tools → Register toolbar** 明确授权运行 `Editor/Toolbar.wang`。注册成功才用同目录临时文件替换清单。编辑源代码后需要重新注册。直接更新清单时，编辑器在轮询时重新读取，不执行项目代码。
2. `left`、`right` 分别放在播放控件组两侧；`top` 放在顶端菜单行；`menu` 只列入工具及全局命令菜单；`hidden` 两处均隐藏。每区按声明顺序放置。空间不足时到 **Tools** 找到完整命令；图片导入始终可从 **Window → Sprite import / 9-slice** 打开。
3. `Run` 只对应 `Editor/Commands/<id>.wang`，上例对应 `Editor/Commands/Report.wang`。点按钮或菜单项后先核对路径，再选择 **Trust and run once**。执行一次需确认一次。挂起时如果清单改变，需重选。命令输出进入控制台。注册和命令都执行实际 Wang 代码，**不是沙箱**；请先审核工程与依赖。播放中、已有任务或未保存时须先停止或保存。

## 热重载按钮

在[项目扩展](desktop-review.md#项目-wang-扩展与热重载)的 `register` 回调中调用 `ui.Button("slow","Slow","慢放","play-after")`。用户点击时，入口收到 `command` 和 `r.target=="slow"`。在回调里用 `ui.TimeScale("0.5")` 即可让本地播放和预览减速。项目按钮也可以放在 `play-before`、`inspector`、`scene`、`game` 等位置。

动态下拉组用 `ui.Tool("pace","blue","Dropdown","Pace","倍速","play-after")` 注册，子项用 `ui.Button("slow","Slow","慢放","group:pace")`。按钮 ID 需匹配 `[a-z][a-z0-9_]{0,31}`。脚本声明中的 `Callback` 只在已信任会话生效，静态 BEUI1 文件不接受这一动作。

## 播放键与时间缩放

播放、暂停、单帧右侧的滑条控制本次本地播放与模型预览。拖到中点是 1 倍，最左端停在当前帧，最右端是 2 倍。点击数值可输入 `0.35` 等倍率，回车确认，Esc 取消。滚轮每格调 0.05，右键或回转箭头恢复 1 倍。窄窗口优先保留数值框。

`play-before` 紧邻播放键左侧，`play-after` 从倍速控件右侧开始。两区都支持按钮、下拉组与工具菜单溢出。预设使用 `TimeScale:0` 至 `TimeScale:2`，最多两位小数，去掉末尾多余的零。可直接参考 [BEUI1 示例](../examples/inspector-preview/toolbar.beui)，或用项目里的 ToolbarApi 注册。

```wang
ui.Place("quickcode","blue","window:Code","Scripts","脚本","play-before");
ui.Dropdown("pace","blue","Speed","倍速","play-after");
ui.Item("pace","slow","neutral","TimeScale:0.25","Quarter speed","四分之一速");
ui.Item("pace","reset","green","TimeScale:1","Real time","原速");
ui.Item("pace","fast","gold","TimeScale:2","Double speed","两倍速");
```

嵌入式播放由 Windows 玩家接收，独立双开时同时更新两席。联机模式沿用房间的同步时钟。暂停与单步仍可独立操作。倍率只缩放累积时间，固定模拟步长、工程设置中的模拟速度与录制时钟保持原值。macOS 可用检查器模型和动画预览验证倍率。

## Scene / Game 视图扩展 · View tools

用 `scene` 把工程按钮或菜单放在场景标题栏，用 `game` 放在游戏标题栏。**位置和动作不同**：小写 `game` 指按钮放在哪里，大写 `Game` 指切换到游戏视图。视图未显示或标题栏放不下完整按钮时，去 **工具 / Tools** 或全局搜索找同一条命令。没有声明就不留空位。

仓库中的[视图范例](../examples/Editor/ToolbarViews.wang)是默认范例的可选替代入口，不随 MSI 自动启用。新工程先复制上面的 Editor 范例，保留 `ToolbarApi.wang` 和 `Commands/Report.wang`，将视图范例内容用作 `Editor/Toolbar.wang`。已有工具请合并声明，不要覆盖。注册后，场景里的「布景」可以定位对象、打开资源；游戏里的「设备」打开设备选择，「验收」包含镜头检查和控制台。

```wang
ui.Dropdown("author","green","Author","布景","scene");
ui.Item("author","locate","blue","Find","Find object","定位对象");
ui.Place("devices","blue","Devices","Devices","设备","game");
ui.Dropdown("checks","gold","Review","验收","game");
ui.Item("checks","report","gold","Run","Shot checklist","镜头检查清单");
```

**English.** Use lowercase `scene` or `game` as the last argument to `Place` or `Dropdown`. Copy the starter into a trusted project and merge the [view example](../examples/Editor/ToolbarViews.wang) into `Editor/Toolbar.wang`. Use **Tools → Register toolbar** after reviewing the source. A hidden or narrow view still exposes its actions through **Tools** and global search. Opening the project reads only the manifest; each **Run** requires separate confirmation of `Editor/Commands/<id>.wang`. This is not a sandbox or a per-frame script hook.

编辑器与引擎的注册脚本必须同时支持这两个位置。降级前请改用 `top`、`left`、`right` 并重新注册。

## Inspector 操作区

项目代码还可把按钮、分组放在对象检查器底部。示例在 `Editor/Toolbar.wang` 的 `main` 里注册，配合 [字段分组、条件和只读规则](inspector-rules.md)：

```wang
ui.Place("audit","green","Run","Validate","校验","inspector");
ui.Dropdown("links","blue","Locate","定位","inspector");
ui.Item("links","assets","neutral","Project","Project assets","项目资源");
```

在 Tools 注册后，单选对象且没有过滤、未编辑字段、有可用空间时显示。超出宽度的项仍在 Tools 与全局搜索中。Validate 需要另备 `Editor/Commands/Audit.wang`，执行需逐次确认；这是项目命令，不自动传入所选对象，也不会在绘制时执行。没有注册则检查器不显示项目按钮。

## 操作

- 单击父项展开，再点一次、点外部或按 Esc 收起。菜单跟随父项位置，窗口太窄时从 Tools 或全局搜索用「组名 / 命令名」查找。
- 组内直接输入中英文名称或命令 ID，界面语言不限制搜索语言。右上角为匹配数 / 组内总数。使用滚轮、↑↓、Page Up/Down、Home/End，按 Enter 或单击选择。只绘制可见行，最多 12 行。移动鼠标才会更新悬停选项，键盘操作后静止的指针不会抢回选择。
- `▶` 表示要运行项目代码。选择后只显示待确认入口。菜单打开或等待确认时，变更、删除或损坏清单会撤销旧选择。只改源码不会更新清单，也不会替你检查命令文件内容是否改变；执行前要重新审核。
- `Scene` 只切到 Scene 视图，`Find` 只打开对象查找；给它们换名字并不能加载其他场景。这不是 C# asmdef 或任意控件嵌入接口。

## 数据约定

`BEUI1` 首行，UTF-8 无 BOM，LF 分行，1–128 项，总大小不超过 65536 字节。旧版五列及 `ui.Button(id,tint,action,en,zh)` 等效于 `top`。第六列可选且区分大小写；列之间使用单个制表符。

| 列 | 允许值 |
|---|---|
| id | 唯一，匹配 `[a-z][a-z0-9_]{0,31}` |
| tint | `green`、`blue`、`gold`、`neutral` |
| action | `Scene`、`Find`、`Game`、`Devices`、`Project`、`Console`、`Identity`、`window:Code`、`ProjectSettings`、`Performance`、`TimeScale:<倍率>`、`node` 紧跟 1–9 位十进制数字、`Run` 或父项专用 `Dropdown`；不接收 Shell 字符串及任意路径 |
| en / zh | 非空，分别最多 40 字符，不含控制字符 |
| zone | `top`、`left`、`right`、`play-before`、`play-after`、`scene`、`game`、`inspector`、`menu`、`hidden` 或子项专用 `group:<父项 id>` |

父项必须显式指定 `top`、`left`、`right`、`play-before`、`play-after`、`scene`、`game` 或 `inspector`，先声明父项再声明子项，可以交错声明。父子项共享 128 行和全局唯一 ID 限制。拒绝空组、前向引用、嵌套或重复 ID。旧版本不识别分组，回退前改成普通按钮并重新注册。

非法注册不会覆盖现有清单。损坏的清单保留旧布局但禁用项目按钮，系统菜单仍可用。隐藏只是 UI 选择，不是文件访问控制。

## 验证

```powershell
../wang/target/release/wang.exe test tests/Toolbar.test.wang -j 1
../wang/target/release/wang.exe test tests/Toolbar.test.wang --native -j 1
pwsh -NoProfile -File tests/view_tools.ps1

# 以下验证会打开窗口，仅在允许前台测试时运行。
pwsh -NoProfile -File tests/toolbar.ps1
pwsh -NoProfile -File tests/toolbar_groups.ps1
pwsh -NoProfile -File verify-review.ps1
```

`view_tools.ps1` 不创建窗口，在临时项目注册范例，再用原生加载器验证双语菜单、许可检查和损坏清单失效，不能代替标题栏像素与点击验证。串行运行窗口测试。`toolbar.ps1` 覆盖旧版按钮及失败保留，`toolbar_groups.ps1` 在隔离的 128 行项目中用 HWND 消息检查 124 个子命令、悬停、过滤、键盘、热刷新和授权，截图与日志位于 `build/toolbar-groups-*/`。`verify-review.ps1` 运行可复制的示例，还会启动并停止本机 HTTP/WS 测试服务。测试均不替换安装。

验证发行文件时，从 Editor 源码目录执行以下命令。最后一步用 WiX 5 解包，在临时工程中核对原生 EXE、私有字体、示例和三次启动的实际画面，不调用安装程序。它验证的是本地构建，不能替代开始菜单、升级和卸载检查。

```powershell
pwsh -NoProfile -File build.ps1
pwsh -NoProfile -File tools/pack-editor.ps1
pwsh -NoProfile -File tests/toolbar_package.ps1
```
