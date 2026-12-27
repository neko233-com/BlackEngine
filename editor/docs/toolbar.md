# 项目工具栏

在项目的 `Editor/Extensions.wang` 里给函数加 `@Editor.Toolbar`，保存后就能更新按钮和下拉菜单。Wang 编译器生成入口，编辑器负责布局与菜单搜索。项目可使用编辑器内置操作，也可直接绑定 Wang 函数。

## 使用

1. 在顶部 **Wang 扩展** 中点击 **创建注解扩展示例**。若已存在 [Editor/Extensions.wang](../examples/hot-extensions/Extensions.wang)，可在停用扩展后选择 **安装或更新 SDK**，获取 [EditorApi.wang](../examples/hot-extensions/EditorApi.wang)。
2. 在 **code** 中编辑 `Editor/Extensions.wang`。下面的示例可以单独保存为入口文件。合并进现有入口时，只保留一条 SDK 导入。
3. 审查工程源码和依赖，选择 **信任并启用热重载**。打开工程不会执行项目代码。启用后，保存代码、切换选择和点击按钮都可能在本机执行项目代码。授权只在本次打开期间有效。

```wang
import "EditorApi.wang" as ui;

@Editor.Toolbar("Review","画面审查",id="review",zone="left",tint="green",action="Dropdown")
fn Review(){}

@Editor.Toolbar("Find object","查找对象",id="find",zone="group:review",action="Find")
fn FindObject(){}

@Editor.Toolbar("Shot checklist","镜头检查",id="report",zone="group:review",tint="gold")
fn CheckShot(r:ui.Request){
    ui.Status(r.Local("Check framing and contrast","检查构图与画面对比度"));
}
```

点击播放栏左侧的 **画面审查**。选择 **查找对象** 打开内置搜索，选择 **镜头检查** 显示 Wang 回调返回的提示。修改提示并保存，再次点击即可检查热重载。

完整的[工具栏示例](../examples/Editor/Extensions.wang)还包含场景和游戏视图按钮。复制 [Editor 目录](../examples/Editor)时保留 `Commands/Report.wang`，再点击 **安装或更新 SDK**。Windows MSI 的 `Sources/BlackEngine-Editor/examples/Editor/` 已含 SDK。

## 热重载按钮

- 省略 `action` 时，点击按钮执行所标注的函数。它可以无参，也可以接收一个 `ui.Request`。用 `r.Local(en,zh)` 选择文案，`r.Option(module,key)` 读取项目设置，`ui.Status(text)` 显示结果。
- 指定内置 `action` 时，编辑器直接处理点击，函数体保持为空。下拉菜单用 `action="Dropdown"`，子项用 `zone="group:父项ID"`。先写父项，至少一个子项，不支持嵌套。
- `zone` 默认为 `play-after`，`tint` 默认为 `blue`。需要在分组、快捷方式或主题里引用按钮时，建议显式指定稳定的 `id`。静态清单与热重载按钮共用 ID 和总行数限制。
- 保存入口或导入的模块后查看 **Wang 扩展** 中的版本号。若出现编译错误，在 **code** 中定位并保存修正。停用扩展会移除当前会话的脚本按钮，独立静态清单继续生效。

| `zone` | 位置 |
|---|---|
| `top` | 顶部菜单行 |
| `left`、`right` | 播放控件组两侧 |
| `play-before`、`play-after` | 紧邻播放键左侧和倍速控件右侧 |
| `scene`、`game` | 场景、游戏视图标题栏 |
| `inspector` | 对象检查器底部 |
| `menu` | 仅在工具菜单和全局搜索显示 |
| `hidden` | 隐藏按钮及菜单项 |

## 播放键与时间缩放

拖动播放键旁的倍速滑条，在 0 到 2 倍之间调整本次本地播放与模型预览。中点为 1 倍。点击数值可输入 `0.35` 等倍率，回车确认，Esc 取消。滚轮每格调 0.05，右键或回转箭头恢复 1 倍。窄窗口优先保留数值框。

可以把以下代码追加到上面的入口。内置 `TimeScale` 接受 0 到 2，最多两位小数，去掉末尾多余的零。需要按项目设置计算倍率时，在自定义回调中调用 `ui.TimeScale(value)`。

```wang
@Editor.Toolbar("Speed","倍速",id="pace",zone="play-after",action="Dropdown")
fn Speed(){}

@Editor.Toolbar("Quarter speed","四分之一速",id="quarter",zone="group:pace",action="TimeScale:0.25")
fn Quarter(){}

@Editor.Toolbar("Real time","原速",id="normal",zone="group:pace",action="TimeScale:1")
fn RealTime(){}
```

嵌入式播放由 Windows 玩家接收，独立双开时同时更新两席。联机模式沿用房间的同步时钟。暂停与单步仍可独立操作。倍率只缩放累积时间，固定模拟步长、工程设置中的模拟速度与录制时钟保持原值。macOS 可用检查器模型和动画预览验证倍率。

## Scene / Game 视图扩展 · View tools

`zone="game"` 把按钮放在游戏视图标题栏。`action="Game"` 才会切换到游戏视图。视图被隐藏或按钮放不下时，可以在 **工具** 或全局搜索中找到命令。

```wang
@Editor.Toolbar("Find object","定位对象",id="locate",zone="scene",action="Find")
fn Locate(){}

@Editor.Toolbar("Devices","设备",id="devices",zone="game",action="Devices")
fn Devices(){}
```

**English.** Add `@Editor.Toolbar` to functions in `Editor/Extensions.wang` and import `EditorApi.wang`. Choose `zone="scene"` or `zone="game"` for a view header. Review the [sample](../examples/Editor/Extensions.wang), then choose **Extensions → Trust and enable**. Save to reload. Commands also appear under **Tools** and in global search.

## Inspector 操作区

用 `zone="inspector"` 放置全局操作。单选对象、清空筛选并退出字段编辑后，检查器底部会在空间允许时显示按钮。

```wang
@Editor.Toolbar("Project assets","项目资源",id="assets",zone="inspector",action="Project")
fn ShowAssets(){}
```

需要访问当前对象的扩展字段时，在 `@Editor.Inspector` 类中直接给方法添加 `@Editor.Button`。参见[增益重置、条件方法和字段变化回调](../examples/hot-extensions/Extensions.wang)与[检查器规则](inspector-rules.md)。

如果要为内置属性指定提示，可在 `@Editor.Register` 函数中声明规则。以下代码保留缩放编辑功能，并添加双语提示。

```wang
@Editor.Register
fn ScaleHint(){
    ui.Rule("scale","always","edit","Scale","缩放","Relative size","相对尺寸");
}
```

## 操作

- 单击父项展开，再点一次、点外部或按 Esc 收起。使用 Ctrl+Shift+K 打开全局搜索，输入组名或命令名。
- 组内可以输入中文、英文或命令 ID。使用滚轮、↑↓、Page Up/Down、Home/End 浏览，按 Enter 或单击选择。菜单最多绘制 12 行，移动鼠标后才更新悬停项。
- `Scene` 切换到场景视图，`Find` 打开对象查找。按钮标题只改变显示文案。

## 数据约定

只需固定按钮时，可以直接保存 [Editor/toolbar.beui](../examples/inspector-preview/toolbar.beui)。编辑器读取静态配置并监听修改。删除该文件即可撤下静态按钮。注解扩展不会生成或改写它。

首行写 `BEUI1`。使用 UTF-8 无 BOM、LF 换行，列之间用一个制表符。静态数据与脚本工具合计最多 128 项、65536 字节。分组也占一项。省略第六列时，普通按钮放到 `top`。

| 列 | 允许值 |
|---|---|
| id | 唯一，匹配 `[a-z][a-z0-9_]{0,31}` |
| tint | `green`、`blue`、`gold`、`neutral` |
| action | `Scene`、`Find`、`Game`、`Devices`、`Project`、`Console`、`Identity`、`window:Code`、`ProjectSettings`、`Performance`、`TimeScale:<倍率>`、`node` 后接 1–9 位十进制数字、`Run` 或父项专用 `Dropdown` |
| en / zh | 非空，分别最多 40 字符，不含控制字符 |
| zone | 上表中的位置，子项使用 `group:<父项 id>` |

父项须指定可见区域，子项必须在同一来源内跟随已声明的父项。空组、嵌套、重复 ID 和非法动作会导致解析失败。损坏清单会禁用项目按钮并撤销旧选择，系统菜单仍可用。

静态 `Run` 只运行 `Editor/Commands/<id>.wang`，每次选择都需审查源码并确认 **信任并执行一次**。例如，`id` 为 `report` 时使用 `Editor/Commands/report.wang`，在区分大小写的文件系统上请按 ID 命名。命令输出进入控制台，等待确认期间修改清单会取消请求。静态文件不能声明 `Callback`，注解按钮不能使用 `Run`。项目代码在本机执行，隐藏按钮不构成访问控制。

## 验证

在 `editor/` 目录使用 PowerShell 7.7 或更新版本。无窗口测试先运行工具栏单元测试，再用原生加载器验证静态双语菜单、许可检查和损坏清单失效。

```powershell
. ./tools/resolve-compiler.ps1
$wang = Resolve-EditorCompiler
Invoke-BeProcess $wang @('test','tests/Toolbar.test.wang','-j','1')
Invoke-BeProcess $wang @('test','tests/Toolbar.test.wang','--native','-j','1')
pwsh -NoProfile -File tests/view_tools.ps1
```

以下 Windows 验证会打开窗口，请串行运行。`toolbar_groups.ps1` 用 128 项清单验证悬停、过滤、键盘、热刷新和一次性授权。`verify-review.ps1` 还会启动并停止本机 HTTP 和 WebSocket 测试服务。

```powershell
pwsh -NoProfile -File tests/toolbar.ps1
pwsh -NoProfile -File tests/toolbar_groups.ps1
pwsh -NoProfile -File verify-review.ps1
```

验证 Windows 发行文件时，使用 WiX 5 解包并核对原生程序、私有字体、注解示例和回调。`toolbar_package.ps1` 不执行安装，加 `-AllowForeground` 可检查授权前的窗口画面。

```powershell
pwsh -NoProfile -File build.ps1
pwsh -NoProfile -File tools/pack-editor.ps1
pwsh -NoProfile -File tests/toolbar_package.ps1
```
