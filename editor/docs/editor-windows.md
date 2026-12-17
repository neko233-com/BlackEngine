# 独立工具窗口与 Inspector 分组

通过 Window 菜单打开 Console、Performance 或项目面板。重复打开同一 ID 复用窗口。最多同时打开八个，每个窗口保留自己的滚动与折叠状态。Dock 将工具收回原工作区，项目面板回到 Panels。关闭主窗口会释放其余窗口。

参考 [Windows 示例](../examples/Windows/Editor/panels.beui)。将示例目录中的文件放入项目 Editor 目录。字段之间使用一个制表符。

```text
BEPANEL2
panel	inspector	Scene Tools	场景工具
group	rendering	Rendering	渲染
group	camera	Camera	相机
metric	camera_zoom	Zoom	缩放	zoom
button	look	Frame selected	聚焦选中物体	Focus
end
end
```

- BEPANEL2 中 ID 为 inspector 的页同时在单选场景对象的 Inspector 中显示，须有足够的剩余高度。BEPANEL1 仍可用。
- group 与 end 配对，最深八层。用左侧目录定位分组并打开父级。Panel Designer 可调整层级、克隆、删除和撤销整棵子树。按钮只接受已注册命令。
- 样式支持 grid-column 的 auto、span 1 到 span 12 和 1 / -1。实际跨度受当前列数限制，交互状态不能修改几何布局。参见 [Panels 样式](../examples/Panels/Editor/theme.css)。

## 增量回放

```powershell
pwsh -NoProfile -File tools/be.ps1 cui panels editor/examples/Windows/Editor examples/input/editor-windows.steps.tsv
pwsh -NoProfile -File tools/be.ps1 cui panels editor/examples/Windows/Editor examples/input/nested-windows.steps.tsv
pwsh -NoProfile -File tools/be.ps1 cui panels editor/examples/Panels/Editor examples/input/panels-spans.steps.tsv
```

报告记录窗口数、可见组和网格单元。summary.json 的 replayCache 标记编译缓存是否命中。录制后端覆盖逻辑、命中与画面，系统窗口焦点和跨显示器拖动仍需原生验证。
