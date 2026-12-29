# BlackEngine Studio · Windows x64 预览版

## 运行

解压 Windows 包到可写目录。在该目录运行 `pwsh -NoProfile -File ./studio.ps1`，追加 `admin` 可直接进入后台。此方式不需要安装 Wang，会在解压目录保存场景、偏好和截图。直接双击 `blackengine-studio.exe` 不会启用外层进程和磁盘看护。

源码开发使用 pwsh 7.7+。本版测试使用 Wang 1.0.0 的 2026-12-11 构建，SHA256 为 `269F9B8B4F9DEE4D1E62D8D959142FD9EEA4C0ECB604CC1586C1AFA6C2948478`。编译器版本号相同也可能采用不同语法。优先读取 `WANG_EXE`，其次查找本机已核对散列的 `build/toolchain/wang.exe`、相邻 Wang 仓库和旧开发目录。仓库不提交编译器二进制。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 studio
pwsh -NoProfile -File ./tools/be.ps1 studio admin
pwsh -NoProfile -File ./tools/be.ps1 studio shots
pwsh -NoProfile -File ./tools/be.ps1 studio smoke
pwsh -NoProfile -File ./tools/be.ps1 test tests/Studio.test.wang tests/Desktop.test.wang
pwsh -NoProfile -File ./tools/be.ps1 pack
```

客户端最小可用尺寸为 760 × 520。截图命令在 `build/shots` 写入 `studio.png`、`admin.png`、`lighting.png`、`material.png`。隐藏窗口检查会创建真实的 Win32 HWND，绘制、发送 F2、验证后台切换并让系统关闭窗口。打包时再次解压生成的 ZIP，从包内启动脚本执行此检查。

### 实测关键帧

![编辑器，Hierarchy、Scene、Inspector 和 Project 并排显示](studio/studio.png)

![后台模板，共享场景实体表与 Inspector](studio/admin.png)

[查看 Lighting 扩展窗口](studio/lighting.png) · [查看 Material 扩展窗口](studio/material.png)

## 日常操作

| 操作 | 效果 |
|---|---|
| F1、F2 | 在编辑器和后台布局间切换，共用场景、选中对象与撤销栈 |
| 拖分隔条 | 调整左右面板和底栏。Ctrl+Shift+S 保存当前两套布局至 `.be/studio.layout`，下次交互启动恢复。Window 菜单可重置，重置后再次保存即可覆盖偏好 |
| Hierarchy 搜索、场景单击、后台表格 | 按名称筛选和选择实体。滚轮可翻动列表，在视口内滚动可缩放 |
| 右键拖动、F、F3 | 水平环绕场景、复位视角、显隐网格 |
| W、E、R | 移动、旋转、缩放。按下彩色箭头、圆环或方块锁定单轴，直接拖物体可自由调整。实时预览，松开提交一次，Esc 或失焦取消。方向键微调，G 切换网格吸附 |
| Inspector | 单击数字并输入，方向键上下微调。Enter 提交，Tab 提交并切到下一个，Esc 取消。颜色通道取 0 至 255，V 显隐对象，C 挂载或移除相机 |
| Ctrl+Z、Ctrl+Y | 撤销与重做选择、变换、显隐、颜色、增删、复制和相机挂载。最多 32 条，加载场景时重置 |
| Ctrl+N、Ctrl+D、Delete | 创建立方体、原位复制选中对象、删除选中对象。复制后可用方向键把副本移开 |
| Ctrl+P | 进入或退出 Play 快照编辑。退出时回滚临时属性，恢复编辑历史。此模式尚未运行完整游戏循环 |
| Ctrl+S、Ctrl+O | 保存、加载 `Scenes/SampleScene.scene`。原子替换文件，改写前保留一份 `.previous`。加载先校验，拒绝截断记录。保存内建网格、变换、可见性、材质颜色、场景光照和挂载的相机。打开会替换当前编辑内容，请先保存 |
| Ctrl+5、Ctrl+Shift+C、Ctrl+6 | 切换项目网格、控制台和扩展列表 |
| Ctrl+7 | 打开 Lighting。拖动滑条可实时调节环境光和光源强度。Tab 切焦点，方向键调节，空格操作开关或按钮 |
| Ctrl+8 | 打开 Material。滑条调整色块预览，Apply Albedo 写入选中实体并产生一条可撤销记录，Revert Preview 复原色块 |

## 自定义窗口

在 Wang 中保留一个 `panel.Panel`。根节点下可嵌套行列，子节点使用整数像素和剩余空间权重。尺寸变化时调用 `panel.layout` 或由 `panel_view.draw` 负责重排。

```wang
import "editor/Panel.wang" as panel;
import "ui/Flex.wang" as flex;
@Version("1")

pub fn custom_window() -> panel.Panel {
    const p = panel.panel_new(1, "column");
    const root = flex.node(p.tree, 1);
    root.pad = 8;
    root.gap = 6;
    flex.add(p.tree, 1, 2, "row", 26, 0);
    flex.add(p.tree, 1, 3, "row", 26, 0);
    panel.bind(p, 2, "slider", "Opacity", 80, 0, 100);
    panel.bind(p, 3, "toggle", "Preview", 1, 0, 0);
    panel.set_style(p, 2, -1, -1, 0x589aec, true, 4);
    return p;
}
```

在 `panel.pointer` 传面板局部坐标。用 `panel.key` 处理键盘。返回非零控件 ID 时从 `panel.control(p, id).value` 读取新值。可用 `flex.absolute` 放置叠层，设置 `clip`、`passthrough`、`scroll_x`、`scroll_y` 调整裁切和命中。自绘时可直接使用 `Control.area` 的解算结果与 GDI 绘图函数。颜色均为 `0xRRGGBB`。

在 Studio 内使用 `dock.install` 即可接入 Window 菜单、快捷键、底部标签、布局、绘制、鼠标和键盘导航。参照 [Lighting](../src/editor/LightingWindow.wang) 或 [Material](../src/editor/MaterialWindow.wang) 实现 `dock.WindowHandler`。例如，在 `studio_new` 中用独立的 owner 和命令 ID 注册第二个材质面板。

```wang
const p = material.controls();
const handler = new material.Material { p: p, st: st };
Assert(dock.install(windows, r, 8, 50, "Palette", "ctrl+9", p, handler));
```

`sync()` 在打开、切换选中对象或场景状态刷新时从模型同步控件。`change(id)` 只接收已触发的控件 ID。处理器可以持有面板和 EditorState，请勿持有 Studio 或 Dock，以免形成循环引用。控件可用 `set_style` 覆写文字、背景、强调色、粗体和内边距。颜色和内边距传 -1 继承默认值，`reset_style` 一次清除全部覆写。

菜单和 Inspector 可直接用 `extensions.register` 注册。内置命令占 ID 1 至 25。外部命令处理器用 `poll` 或 `dispatch_next` 消费自己的命令。卸载时调用 `extensions.unregister(a.commands, owner)` 和 `studio.refresh(a)` 取消事件并移除标签。自定义窗口是编译期 Wang 集成，目前不加载 Unity 程序集、UXML、USS 或 C# 工具包。

## 资源管理

```powershell
pwsh -NoProfile -File ./scripts/guard.test.ps1
pwsh -NoProfile -File ./tools/be.ps1 maintain
```

工具入口限制同一工作区同时运行两个受管命令。Windows 系统作业随宿主结束而回收子进程。每条命令有超时，交互会话上限 8 小时，测试每套 20 分钟。请及时保存。编辑器空闲时等待系统消息，窗口暴露时复用上次绘制的 DIB。直接双击打包程序时没有外层 pwsh 看护。

受管进程运行期间约每 250 ms 检查工作区卷，低于 2 GiB 会中止该任务。临时文件和测试副本处于 `.wang-tmp/be-guard` 的独立目录。正常退出立即清理，异常遗留在下次启动、每 5 分钟或手动维护时按 24 小时保留期清理。只处理符合命名、归属和独占锁检查的目录，拒绝链接。不会全盘扫描或删除本机其他工程的编译器缓存。

## 已知边界

Windows 桌面使用 VM 和 Win32 GDI。原生 AOT 尚不支持 `ptr` 及部分数学与集合内置函数。场景预览使用正交投影和面排序，复杂网格的遮挡可能与游戏渲染结果不同。Project 显示当前场景网格，仍缺完整资源浏览、任意拖拽停靠、多选层级编辑、Prefab 工作流和 Unity 插件兼容。UI 尚未通过 Unity 逐像素对比或长时间生产负载验收。
