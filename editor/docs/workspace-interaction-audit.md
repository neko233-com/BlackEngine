# 编辑器交互核对表 · 2026-12-13

参照物是用户提供的 Unity 7000.0.0a21 默认布局与 2 by 3 截图。另查阅 [Unity 7 Alpha 导览](https://vervecode.dev/en/gamedev/unity-7-editor-tour/)、[Scene 操控](https://docs.unity3d.com/es/current/Manual/SceneViewNavigation.html)、[Game 视图](https://docs.unity3d.com/cn/2023.2/Manual/GameView.html)、[布局](https://docs.unity3d.com/cn/2018.3/Manual/CustomizingYourWorkspace.html)、[属性上下文菜单](https://docs.unity3d.com/ja/current/ScriptReference/EditorApplication-contextualPropertyMenu.html)。[Unite Seoul 2026](https://www.youtube.com/watch?v=E4fK_B8ys9Y&t=692s) 只取得公开索引，未取得可逐帧检查的画面；旧手册用于交叉核对通用手势，不作为 Alpha 的像素基准。

## 从输入到结果

下面是本轮修改及复测步骤。表中单元测试指无窗口的逻辑覆盖，**并不证明**窗口焦点、真实拖动、坐标命中、帧率或截图通过。入口在 src/workspace.wang。不要为了验收让正在使用的桌面失焦。

| 区域 | 操作与预期 | 逻辑覆盖 / 仍需实机复测 |
|---|---|---|
| 菜单 | 打开 File，横向悬停或按左右键换菜单；同标题再点或 Esc 关闭，不能向 Scene 透传。项目下拉和 Ctrl+Shift+K 命令面板不加入轮转 | toolbar.test；真实悬停待验 |
| 视口放大 | 在 Scene、Game、Hierarchy、Inspector、Project/Console 标签双击或在面板上 Shift+Space。Esc 恢复，不重写布局；输入框内不能误触 | layouts.test 测边界和分隔带；layout_ui 探针待验 |
| 2 by 3 | 拖动 Hierarchy / Project；Esc、失焦、改变窗口尺寸取消。放手后保存快照、F2 命名、切换布局、载入、Delete 二次确认删除。空槽不能载入 | layouts.test 覆盖 BEL1/2/3/4、1920/2560/3840、最小宽度、损坏记录与删除；跨进程恢复待验 |
| Scene | 默认 Persp、Move。F 按几何范围取景，Shift+F 跟随活动节点平移；Alt 环绕保持平移后的中心，失焦取消。方向器点轴、点中心切换投影，Shift 点中心回透视斜视；右键选视角，锁定后拖动不能旋转。正对轴时重叠方向从菜单选 | scene.test 覆盖投影、极点、锁定与命中矩形；HWND 滑动和 4K 可读性待验 |
| Scene 工具 | 网格显示与磁吸分开，分别点移动、旋转、缩放步长；完整菜单仍可按轴对齐。场景默认不显示分槽标签和底部长条，拖手柄时保留提示 | snap_panel.test、scene.test、move_handles.test；手柄遮挡待验。编辑态的角色是槽位排布，不是运行坐标 |
| Game | Scale 拖动、预设或 Esc 回滚，静态预览 25–400% 相对适配尺寸，指针滚轮放大，中键平移，Fit 复位。Play 不超过 100%。Stats 区分预览与运行；音频/键盘可预设下次单人播放，运行状态按玩家回执。静态相机选项移入 Gizmos ▾ | game_aspects.test、game_frames.test；真实玩家输入、静音与窗口交接待验 |
| 文档焦点 | Ctrl+3 只聚焦 Inspector，顶部左右箭头返回/前进最近 32 条对象选择，不向文档写撤销。切 Game 不再自动切到游戏设置，Ctrl+Z / Ctrl+S 跟随检查器文档。Window → Game Settings Inspector 显式切换，Object 返回；无效输入不能先换选中项 | authoring、shot_ui、solo 探针仅静态检查，待验 |
| Hierarchy | Ctrl+4 聚焦树而非弹查找框，Ctrl+F 在树内查找。Alt 点折叠三角递归处理本分支，普通点击保留子分支折叠状态 | ancestry.test；多选拖动与树联动待验 |
| Project | 2 by 3 默认单栏树，工具栏树形按钮切换。三角展开，左右键沿父子关系导航，单击仅选中，缩略图仍可按需加载；Space 预览图片，双击/Enter 打开。Ctrl+5 不重置当前目录，离开后返回按路径恢复 | browser.test；有界展开 32 个目录、8192 行，单栏搜索分批遍历未展开目录，限 512 个目录 / 32768 步，F 定位。实际大工程磁盘延迟待验 |
| Inspector | 旋转 Y 显示度，文件保持弧度。拖动轴标签、松开提交一次、Esc 取消。组件右键或省略号菜单，Alt 折叠两个区段。色块进入 RGB 选择器，支持键盘、原值、取消及一次提交；多选、只读和外部冲突保护 | component_menu.test；material_ui 探针待验 |
| Console / 扩展 | 检查 Console 的聚焦、搜索、折叠和窗口切换；项目注册命令不作为内置菜单自动安装，工具栏注册按项目显式启用 | console_interactions.test、toolbar.test、MSI 复建；未做窗口压测或 Unity 插件兼容性认证 |

## 未覆盖与下一轮验收

- 单窗口已支持嵌套分割、面板交换、单标签与整组移动、整组合并、四边停靠、三个可命名快照与临时单面板放大。参见[操作说明](layout-groups.md)和[布局回放](layout-replay.md)。
- 交互参考 [Unity 7 工作区手册](https://docs.unity.com/en-us/engine/7000.0/manual/extending-the-editor/customizing-your-workspace)与 [Unity 6.6 工作区手册](https://docs.unity.com/en-us/engine/6000.6/manual/extending-the-editor/customizing-your-workspace)中的拖动轮廓、浮窗和布局文件操作。仅核对手册文字说明，尚未逐帧对比官方动图。
- 跨项目布局文件支持新建、尺寸预览、重读和确认。已验证录制回放与原生文件存储。系统选择器和真实窗口遮挡待原生 GUI 实测。
- [planned] 原生多窗口拆出、跨屏停靠、屏幕断开恢复和动态布局列表。
- [planned] 完整 Rect / Transform 工具、任意轴旋转、可切换 Center/Pivot 与全量组件扩展。当前模型仍以 Y 轴角为主，不渲染无后端的假开关。
- [planned] Game 多 Display、运行中玩家视图超出适配比例的缩放与平移、运行期 Gizmos、完整 GPU/Profiler 指标。音频与键盘按钮不等价于 Unity 全部运行期快捷键。
- 前台授权后，用独立测试工程在实际客户区 1920×1080 和 3840×2088，分别对两种布局、两种语言复测以上操作。每步核查目标面板、选中 ID、撤销栈、实际保存路径、退出前后偏好与截图；未完成前不计算相似度。

## 无窗口复验

运行 `pwsh -NoProfile -File tools/verify-headless.ps1 -Full`。通过后构建 EXE、打包 MSI、运行 `pwsh -NoProfile -File tests/toolbar_package.ps1`。[上轮记录](../openspec/changes/editor-interaction-parity/verification.md) · [本轮记录](../openspec/changes/editor-migration-workflows/verification.md)。安装与窗口复测是单独的授权步骤。
