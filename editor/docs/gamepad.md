# 在 Project Settings 中改手柄按键

适用于 2D、3D **gameplay** 工程。停止正在进行的任务，按 **Ctrl+,**，选 **Gamepad / 手柄映射**。没有配置文件也能看到默认值；打开、滚动和关闭都不会创建文件。

## 示例：用 B 拾取，RT 边向右移动边环绕

1. 点 **South / A**，点 **Swap bindings**，再点 **East / B**。这两键的全部动作一次性交换，可以一次撤销。默认 B 未绑定，交换后 A 即解除绑定。
2. **Ctrl+F** 搜索 `rt`、`Right trigger` 或“右扳机”，选中该行。勾选 **Right** 和 **Action 1**。右上显示 18（2 + 16）。同一动作可以绑定多个键。
3. 按 **Ctrl+S**，退出设置，**重新构建**。3D 中 B 拾取、RT 向右移动并向左环绕；2D 中 B 选择第 3 张升级卡。动作标签说明模板的用法，不会生成业务代码。

左栏只绘制可见行。滚轮不改变当前编辑对象；↑/↓、Page Up/Down、Home/End 在匹配项之间移动，Enter 选中。Esc 先清搜索，再取消交换，最后退出。蓝线表示与模板默认值不同，不代表未保存。

- **Unbind** 解绑、**Restore binding** 恢复当前键、**Reset all** 恢复全部键。修改进入独立草稿，支持 Ctrl+Z / Ctrl+Y，最多回退 48 次。不会连带保存场景或 Player。
- 有修改时不能直接关掉设置或切页。保存失败后保留草稿；先对照磁盘确认自己的调整，再连续点两次 **Reload** 丢弃草稿并重读。外部工具修改配置后不要直接覆盖。配置损坏时先修复原文件，再重载。
- 手柄页不录制硬件输入，不改触摸，也不支持运行中热切换。键盘请使用独立的 [Keyboard 页](keyboard.md)。十字键与左摇杆共用四方向。Start + Select 是保留的重置组合键，不能分配给单键。

## 文件及验证

工程根目录 `gamepad.settings.json` 是不超过 4096 字节的 UTF-8 普通文件，只写非默认值。例如上例：

```json
{"format":"be.gamepad/1","south":0,"east":64,"rt":18}
```

字段名区分大小写，禁止重复、未知字段、链接、负数或非整数；0 表示解绑，最大 127。恢复默认并保存后只留 format。详见 [引擎按键表](../../docs/player-gamepads.md)。配置编入玩家，不能通过美术资源热更替换。

使用兼容的 Wang CLI，按[启动说明](../../docs/unified-editor.md#启动)准备锁定的 GUI 包。从 `editor/` 逐个运行窗口测试。四端探针另需引擎各目标构建工具、Node 能找到 playwright-core、Edge 和可用的硬件 WebGPU。

```powershell
. ../scripts/guard.ps1
$env:WANG_EXE=Get-Wang
pwsh -NoProfile -File tests/pad_storage.ps1
pwsh -NoProfile -File tests/pad_ui.ps1
pwsh -NoProfile -File tests/pad_ui.ps1 -Sprites
```

对每个窗口测试打印的 Gamepad evidence 目录分别执行一次（2D 追加 `-Sprites`）：

```powershell
$out=Read-Host 'Gamepad evidence'
pwsh -NoProfile -File tests/pad_players.ps1 -Engine ../BlackEngine -Project "$out/手柄 QA" -Evidence $out
```

仅用新建的隔离测试工程。探针不安装应用，不接管已打开的窗口；Windows 和 Web 使用模拟手柄报告，Android 核对 DEX 和宿主 JVM，iOS 只核对源码。实装及实体手柄是独立验收项。
