# Inspector 和 Console

拖动 Transform 或 Material 标题右侧的点阵到另一行，可以交换显示和 Tab 遍历顺序。Esc、丢失捕获、窗口改变或场景修订变化都会取消操作。排序只在当前窗口生效。Material 的 Remove 沿用场景撤销，Transform 受保护。

打开 Console 后，点标签栏右侧的浮窗图标。拖动标题栏移动，拖动右下角调整大小。窗口与原标签共用日志、筛选和选择。点击 Dock Console here 回到原组，或点标题栏的 Dock、Dock1 等现有分组。跨组停靠保存到布局，可用 Ctrl+Alt+Z 撤销。浮窗在编辑器客户区内，暂不支持独立操作系统窗口。

## 无头复验

```powershell
pwsh -NoProfile -File ./tools/be.ps1 cui docking examples/input/workspace-tools.steps.tsv
```

计划文件以制表符分列。component-order 接受 material、transform、cancel。float-console 接受 open、move、cancel、resize、return 或目标组名。expect 对 floating、materialFirst 与 together 进行断言。回放在独立项目中记录指针输入与 1920×1080 PNG，不连接已经打开的编辑器进程。
