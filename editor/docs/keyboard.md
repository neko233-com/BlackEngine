# 在 Project Settings 中改键盘按键

适用于 Demo2D、Demo3D 带 `src/gameplay.wang` 的工程。停止当前任务，按 **Ctrl+, → Keyboard / 键盘映射**。打开页面只读配置，不执行工程脚本，也不创建文件。

## 示例：J 向左、K 同时向右并触发动作 1

1. 选中 **A**，点 **Swap bindings / 交换按键**，再点 **Find by key / 按键定位** 并按 **J**。默认 J 未绑定，所以交换后 A 解绑、J 向左。一次撤销即可恢复两键。
2. 再点 **按键定位** 并按 **K**，勾选 **Right / 右** 和 **Action 1 / 动作 1**，确认右上角显示 **18**。动作 1 在 3D 模板中向左环绕，在 2D 中选择升级 1。标签只解释模板，不会改工程代码。
3. **Ctrl+S** 只保存键盘映射，重新构建玩家后生效。场景、玩家设置和[手柄映射](gamepad.md)不随之保存。不是运行时热切换。

按键定位仅在点击后读取当前编辑器窗口的按键事件，不监听全局输入。单独定位只选择一行，不会更改绑定。小键盘数字需打开 Num Lock；按键按 Windows 虚拟键识别。**R 保留用于重启**。不支持录制组合键、修改编辑器快捷键或触摸手势。

**Ctrl+F** 搜索标准名（如 `KeyW`、`Numpad2`）、英文或中文标签。列表只绘制可见行；滚轮不改变选中键。可用 ↑/↓、Page Up/Down、Home/End 移动，Enter 确认。Esc 依次取消定位、清除搜索、取消交换、退出。蓝线表示偏离模板默认值。

- **Unbind / 解除绑定** 清空当前键；**Restore binding / 恢复此键默认** 只恢复当前键；**Reset all / 恢复全部默认** 也是一次可撤销的修改。
- **Ctrl+Z / Ctrl+Y** 在本页撤销或重做（最多撤销 48 次）。有未保存修改时不能关闭或切页。外部修改、链接或文件损坏会阻止覆盖；保留草稿供核对，确认要丢弃时连续点两次 **Reload / 重载**。原文件损坏时请先修复。

## 文件与默认值

工程根目录可选的 `keyboard.settings.json` 为 UTF-8 普通文件，最大 4096 字节。只保存非默认项；示例对应：

```json
{"format":"be.keyboard/1","KeyA":0,"KeyJ":1,"KeyK":18}
```

字段名区分大小写且不可重复。可用键为 `KeyA` 至 `KeyZ`（除 `KeyR`）、`Digit0` 至 `Digit9`、`Numpad0` 至 `Numpad9`、`ArrowLeft`、`ArrowRight`、`ArrowUp`、`ArrowDown`、`Space`。值为 0 至 127 的整数；0 显式解绑，省略使用模板默认值。可以多键触发同一动作，也可以在一键上勾选多个动作。

| 动作 | 值 | 2D 默认 | 3D 默认 |
|---|---:|---|---|
| 左、右、上、下 | 1、2、4、8 | A、D、W、S 和方向键 | 同 2D |
| 动作 1、2、3 | 16、32、64 | 主键区及小键盘 1、2、3 | Q、E、空格 |

其他键默认未绑定。全部恢复后保存，文件只保留 `format`。

## 集中验证

使用兼容的 Wang CLI 和支持 `be.keyboard/1` 的 BlackEngine。按[启动说明](../../docs/unified-editor.md#启动)准备锁定的 GUI 包后，从 `editor/` 运行测试。窗口测试逐个运行；每次生成独立临时工程和本地用户配置，定向向测试窗口发送消息，不占用已开的项目。

```powershell
. ../scripts/guard.ps1
$env:WANG_EXE=Get-Wang
openspec validate --all --strict --no-interactive
& $env:WANG_EXE test tests
& $env:WANG_EXE test tests --native
pwsh -NoProfile -File tests/pad_storage.ps1
pwsh -NoProfile -File tests/keyboard_ui.ps1
pwsh -NoProfile -File tests/keyboard_ui.ps1 -Sprites
pwsh -NoProfile -File tests/pad_ui.ps1
pwsh -NoProfile -File tests/pad_ui.ps1 -Sprites
```

在每次打印的 **Keyboard evidence** 目录查看 1920×1080 的中英文原图、`edit.log`、`reopen.log` 和 `键盘 QA/keyboard.settings.json`。探针检查保存、冲突、重开、受保护文件哈希与引擎的 50 项解析结果；这不代表实体键盘、玩家运行、设备实装或发布验证。仅使用本轮新建的标记工程另做玩家构建和输入验收。
