# 在编辑器和命令行检查空间 UI

把[示例](../examples/preview/Station.canvas)放进工程的 `assets/` 目录，在 Project 搜索 `t:canvas`，单击资产。Inspector 会显示一个共用引擎深度缓冲的检查场景。2D 和 3D 工程采用相同的画布格式，预览不会启动玩家、执行工程脚本或写入工程。

## 找出点击被遮挡的位置

1. 单击预览中央的 ACTIVATE BEACON。示例中的按钮编号为 9，所属表面为 1。状态栏显示画布局部坐标。
2. 开启「前景遮挡」，再点相同位置。立柱会挡住按钮中心。此时应提示未命中画布。
3. 切换透视和正交，调节偏航、深度与不透明度。修改视角会清除上一次取样。方向键左右调节偏航，上下和滚轮调整深度，PageUp 与 PageDown 调整不透明度，Home 恢复默认参数。
4. 在 F8 的诊断数据中检查 `canvasPreview`。Inspector 使用 384×216 的离屏目标。它按颜色合并矩形，最多提交 6,144 个预览矩形。复杂画面会将 `sampleStep` 提高到 2 或 4，拾取也使用对应采样点。素材修改后重新载入，解析失败会清除旧画面与旧命中。

这里只预览资产及遮挡关系。场景内摆放、保存控件位置、运行时事件绑定和原生 GPU 提交仍需单独接入。预览参数不会写回资产。

## 对比同一资产的多个视角

在根目录的 pwsh 7.7+ 会话执行。以下命令生成本地 HTML、JSON 和 PNG，输出目录在 `build/previews/` 下。点击报告中的画面可复制探测坐标。报告上的命中值来自生成时的探测点，换位置需要重新执行命令。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 preview canvas ./examples/preview/Station.canvas ortho capture cover=1 capture cover=0 perspective yaw=30 depth=5500 opacity=230 capture
```

Agent 使用相同的参数。下面的命令只向标准输出写两行数据，不生成 HTML、PNG 或持久化报告。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 cui canvas ./examples/preview/Station.canvas 'probe=384,216' capture cover=1 capture
```

每行只含 `hash`、`pixels`、`surface`、`target`、`localX`、`localY`。哈希使用字符串，避免大整数精度损失。没有命中时表面、控件和坐标均为 −1。能看到画布但没有按钮时仅控件为 −1。按命令顺序对应每次采样。

| 参数 | 含义及范围 | 默认 |
| --- | --- | --- |
| `ortho` 或 `perspective` | 正交或透视 | 正交 |
| `yaw` | 偏航角，−75 至 75 度 | 0 |
| `depth` | 相机前方距离，2,000 至 12,000 毫米 | 5,000 |
| `opacity` | 不透明度，0 至 255 | 255 |
| `cover` | 0 隐藏、1 显示测试立柱 | 0 |
| `probe` | 768×432 目标图像素坐标，左上角为 0,0 | 384,216 |
| `capture` | 用当前参数采样。末尾未指定时自动追加 | 单帧 |

参数顺序有效，每次调用最多 256 条指令和 48 帧。采样间隔 500 毫秒只用于报告播放。预览在分辨率不同的目标上有不同的像素中心和哈希，比较时请使用一致的渲染尺寸。

## 资产文件

`BECANVAS1` 使用 UTF-8 无 BOM，字段用制表符分隔，行尾可以用 LF 或 CRLF。当前内置位图字体只支持可打印 ASCII。文件最多 32 KiB，最多 256 个控件。

- 首行依次为 BECANVAS1、纹理宽、高、圆角半径、背景色。范围为 1 至 768 像素宽、1 至 512 像素高，圆角最多为短边一半。
- 控件行依次为种类、父 ID、局部 X、局部 Y、宽、高、RGB、文字。种类为 `panel`、`button` 或 `text`。所有颜色用六位十六进制，不带井号。非文字控件最后一列填 `-`，文字列支持 1 到 96 个可打印字符。
- 按文件顺序从 0 给控件编号，−1 表示画布根节点。只允许引用已经定义的父节点。左上角为局部原点，偏移范围 ±4,096，宽高范围 1 至 4,096。父节点裁剪子节点。全部控件裁剪后累计面积上限为 1,048,576 像素。
- 按钮的文字应单独放在子节点中。默认仅按钮响应点击，文字不抢占命中。调整行顺序后需同步更新父 ID，按钮编号也可能变化。

游戏宿主通过 [canvas_asset.decode(text)](../src/ui/canvas_asset.wang) 得到 Asset。先检查 `error` 为空，再使用 `panel`。多份实例需要各自设置稳定且唯一的表面 ID。可用 [world.pin](world-canvas.md) 对齐屏幕矩形，或直接设置三维位置、朝向与世界尺寸。宿主负责保存自己的业务 ID 映射和响应按钮。
