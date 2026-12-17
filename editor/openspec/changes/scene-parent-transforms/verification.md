# 2026-12-13 · Windows x64

证据均为仓库本地 build 下的临时目录，不随包发布。验证用新建 demo3d 工程和独立应用 ID，不修改用户常驻工程。

- `build/row-suite-7ddfc926cde3469abf3739da3a9d1400`：Wang 解释器 256 项通过；原生 34 文件、同一批 256 项通过，无 unsupported。包含局部和世界坐标、手柄预览、折叠映射、吸附和子树移动。
- `build/debug-check-7cfb43194db245ac85e9b7e12a75393f`：真实窗口回归含多选、框选、层级菜单、吸附、透视与网格。增加折叠子树移动后，`build/debug-check-3cd130f0fcc64ba3b64005f290c38642` 复跑 row_edit_ui 两种模式、toolbar、toolbar_groups、verify-authoring 和 parent_ui -Players。
- `build/parent-ui-ed3e2de57b164a01af08c1dcdfcc1099`：对测试 HWND 发送定向消息，挂接 901 → 902 → 903，拒绝循环与不等比父级，折叠、整树移动、脱离、撤销与重做，通过 Inspector 改父级，GPU 拾取子级，保存并另起进程重开。不是人工桌面操作。以手工编写的无层级场景作对照，Windows D3D12、Android、Web 和 iOS 源码归档中的 BE2 均为 21714 三角形，SHA-256 为 `D67DA695CBD1742082447F00885E61C1B65651ED6B666840403BC4E3BDCCA8E1`。
- 实装使用较早一次相同几何的导出 `build/parent-ui-7af6c512737e4c4e8f0624d2a0d91023`，不是重复计算两轮安装。Windows QA MSI 安装后 21 项回读通过，windows-verified.json 的第 5 份安装资源与上面摘要相同。MuMu 实例 0 Android 15 x86_64 核对安装包、前台与冷启动，mumu/report.json 的场景摘要相同，tick 0/24 回读不同。两边只卸载此次 QA 游戏。未重装用户 Editor，未在 iOS 真机、真实 Android 手机或浏览器运行此次导出。

限制：这不是任意 3D 变换、运行时改父级或骨骼动画。整棵树的复制、粘贴为子节点及父子递归显隐不在本次范围。参数化回放数不可作独立平台实装测试数。
