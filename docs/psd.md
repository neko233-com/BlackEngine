# PSD → Wang 预制体

## 在编辑器直接导入为 UI 画布

把 PSD 放在工程的 `assets/` 下，在 Project 面板选中它，点击「导入 PSD」，填写新目录名并确认。工程打开和文件选择都只读。后台完成后选中 `screen.canvas`，可进入[设计器](canvas-assets.md)。在未安装 Photoshop、Node 或第三方插件的机器上也能使用。

```text
be ui import-psd menu.psd Game/assets/Menu
be ui inspect Game/assets/Menu/screen.canvas
be ui profile Game/assets/Menu/screen.canvas Game/assets/Menu/labels.json
be ui reimport-psd updated.psd Game/assets/Menu
be ui render Game/assets/Menu/screen.canvas menu.png --profile Game/assets/Menu/labels.json --lang zh-CN
be ui render Game/assets/Menu/screen.canvas world.png --world
```

### 手工和 Agent 协作

1. 美术在 PSD 中保持图层 ID 不变。导出器没有写入 lyid 时，为每层提供在同父级内唯一的名称。无 ID 的图层改名或换父级会被视为新图层，旧图层仍保留。重复或无可靠依据的身份会阻止导入。
2. 设计师在画布内编辑锚点、轴心、位置、尺寸、字体、描边或图层可见性。文字可用 Shift+Enter 换行，也可以直接粘贴多行内容。「统一字体」清除局部字体覆盖，保留行高、描边和阴影。Agent 可先用 `inspect` 取 revision，再执行 `be ui apply Game/assets/Menu/screen.canvas edits.json --expect REVISION`。原文已改变时操作失败，重新读取后再决定如何处理。
3. 文件更新后，在同一个 PSD 提示框填写原目录名，点击「重新导入」。导入器对比上次设计值、当前画布和新版 PSD。RectTransform 的父级、锚点、轴心和偏移量作为整体保存。保留被编辑过的文字、字体、富文本、颜色、显隐、手工 RectMask、手工控件和同级排序。未覆盖的字段跟随设计稿。保留已有名称和 UID，profile 文件、按钮动作和字段绑定不会被重写。
4. 在 PSD 中删除的图层留作可检查的孤立图层，统计在 orphaned 内。已在画布中删除的分支保持删除状态，后续新增子层也不会让它复活。源图层类型变化、循环父级或不明确的身份会停止发布。检查 keptOverrides、added、orphaned、keptDeleted 与 warning。新图层需要新增翻译或动作时，按其 UID 扩充原 profile。
5. `screen.canvas` 的第七个表头字段指向同目录的修订子目录。保留各版本的 PNG、`source.bestate` 和 `previous.bebackup`。导入器先完整写入新资源，再比较画布原文并原子替换。若保存时有外部修改，现行画布保持不变。回退时先备份当前画布，再将目标版本的 previous.bebackup 恢复为 screen.canvas。旧版无修订号的导入需要一次 `be ui reimport-psd updated.psd Game/assets/Menu --original original.psd`，原图必须对应首次导入的文件。

### 格式和限制

- 支持 RGB 8 位 PSD v1、Raw 和 PackBits。分组映射为 RectTransform，像素层为 Image。PNG 名按引擎规则分配，图层名不能指定文件路径。画布按比例适配 768×512 和覆盖面积预算，PNG 保留源分辨率。
- 支持横排 TySh 多行文本和 EngineData 字体段。字号、颜色、对齐、描边和投影可映射到可编辑的 Label。导入将源字族映射到内置 sans 和 serif，不加载 PSD 指定的外部文件。字形、混合段落对齐、透明度和部分效果存在近似。位图的描边与投影合入导入图像。
- 灰度图层蒙版、分组蒙版、剪贴组和有渲染缓存的蒙版按覆盖率应用。未缓存的灰度蒙版羽化采用有预算限制的高斯近似。影响文字像素覆盖率的蒙版会将该文字层转换为 PNG 并给出提示。
- 入口限 32 MiB、256 个节点，画布文本限 32 KiB，单张 PNG 限 16 MiB，所有图像层合计不超过 16 Mi 像素。竖排、旋转或变形文字、智能对象、无渲染缓存的矢量蒙版、部分调整层及特殊混合模式需在 PSD 副本中预先栅格化。保留原始 PSD。

`be ui verify-psd` 生成技术测试用的分层 PSD 并在临时工程内验证导入、手工修改、重导入、事件和 2D／3D 画面。输出为 1920×1080 的 PNG 及诊断文件。

## 旧版场景预制体转换

[implemented] 在构建机上读取分层 PSD，生成可读的层级文件和去重的透明 PNG。Wang 的 `src/editor/PsdPrefab.wang` 将它转换成 `scene/Prefab.wang` 的真实 `Prefab`，用于实例化和热替换。游戏端不需要 Node、浏览器或 Photoshop。

## 导入

在 BlackEngine 根目录运行，要求 pwsh 7.5+、Node.js 22+、npm。首次用锁文件安装 ag-psd、pngjs 及其依赖，不运行依赖安装脚本。后续导入可离线执行。将示例输入换成已有的 PSD。

```powershell
npm ci --prefix tools/psd --ignore-scripts
pwsh -NoProfile -File tools/import-psd.ps1 -Psd ./art/menu.psd -OutDir ./build/ui/menu
```

成功时 stdout 是一行 JSON，包含描述符路径、宽高、层数、实际写入和复用的**不同 PNG 数**、描述符是否改变以及解析警告。失败返回非零。工程工具也可以导入 `tools/psd/index.mjs`：

- `parsePsd(bytes: Buffer)`：无文件写入，返回 `{width,height,layers,textures,prefab,warnings}`，其中 textures 是相对路径到 PNG Buffer 的 Map，prefab 是 UTF-8 文本内容。
- `importPsd(file, destination)`：同步导入，参数是 PSD 和输出目录的路径字符串。使用独立目录；不支持链接、目录联接或多个导入进程同时写一个输出目录。
- 该模块为 ag-psd 注册不依赖 Canvas 的像素分配器，与依赖另一套全局 Canvas 配置的工具请使用不同进程。

## 文件和 ID

`prefab.bepsd` 是 UTF-8、LF 换行、Tab 分隔的清单。第一行是 `be.psd/1  width  height`，随后每行 11 列：

| 列 | 内容 |
|---|---|
| id、parent | PSD 的非零图层 ID、父组 ID；父 ID 为 0 表示画布 |
| kind | group 或 image。按栈从底向上，组在其父子树内容之前出现 |
| x、y、width、height | 画布左上为原点的绝对像素矩形；允许负坐标，组矩形为子项并集 |
| visible、opacity | 本层局部可见值 0/1、透明度 0–255。PNG 中的 alpha 已乘透明度，不要再乘一次 |
| asset、name | 图像为 `layers/<小写 SHA-256>.png`，组为 `-`；保留中文、空格，拒绝控制字符和空名 |

优先保留 Photoshop ID，改名、移动图层或替换像素仍按同一 ID 更新。无 ID 时用父 ID、类型和名称的摘要生成大于 2³²−1 的键，不受无关层插入影响；改名或换组会改变这种备用键。重号或同组无 ID 的同类型重名层直接拒绝。名字永远不作为文件路径。

## 在 Wang 中使用

从 `src/` 下的 Wang 文件导入模块，使用沙箱内相对路径。先检查 error，成功后再替换运行中的对象：

```wang
import "editor/PsdPrefab.wang" as psd;
import "scene/Prefab.wang" as pref;
import "core/Scene.wang" as scene;
import "assets/Manager.wang" as assets;

@Version("1")
fn main() {
    const doc = psd.Load("build/ui/menu");
    if (doc.error.Len() > 0) { Panic(doc.error); }
    const world = scene.SceneNew();
    const manager = assets.ManagerNew();
    const instance = pref.PrefabInstantiate(doc.prefab, world, manager, 100);
    const next = psd.Load("build/ui/menu");
    if (next.error.Len() == 0) {
        pref.PrefabApply(next.prefab, instance, world, manager);
    }
}
```

`psd.Parse(text, asset_root)` 适用于已读到内存的清单。`Document.layers` 保留父子关系、原始边界、局部可见性及计算后的 effective_visible。每个像素层按原 ID 生成一个带 UV、资产路径和可见性的 XY 平面；画布中心为原点，X 向右，Y 向上，1 单位等于 1 像素，Z 为堆叠次序。组只保存层级，不额外生成几何，也不把 ID 压入嵌套命名空间。当前 AssetManager 管理路径引用；**不代表**通用 3D Player 已能解码这些 PNG 并复刻 Photoshop 的合成画面。解析清单不替代对外部图片的内容校验。

## 增量、失败与边界

- 每次解析并编码输入，逐字节比对已有输出，未变内容不重写。改变一个图层只写新摘要对应的 PNG；损坏的同名缓存可修复。先写同目录临时文件并刷盘，再 rename；最后检查输入及原清单仍相同，原子替换描述符。清单是唯一发布点。中断可能留下未引用的图像或临时文件，不自动删除老版本，避免破坏仍在使用旧图的实例。
- 目标目录内的 `.psd-import.lock` 保护同一导入器的并发写入，普通失败自动释放。异常断电后先确认没有其他导入进程再人工清理残锁。不要手改输出；它们是可再生文件，不是合并用户改动的源码。
- 仅 PSD v1、RGB 8 位、3/4 合成通道、RAW 或 PackBits RLE，标准像素层及正常/穿透组。文件 ≤96 MiB，画布及图层单边 ≤8192，画布和累计图层各 ≤33554432 像素；≤1024 条原始层记录、≤512 个输出节点、≤24 层深度。ag-psd 解析预算 384 MiB，不是整个进程的内存上限。
- PSB、ZIP、空层、非正常混合、半透明组、蒙版、剪贴、文字、矢量、智能对象、图层效果和调整层等不直接支持。请先在美术工具中栅格化，保留原稿。忽略缩略图、合成预览内容、ICC 色彩管理等，不读取外链；检查导入报告的 warnings。本工具不是完整 Photoshop 渲染器。

## 本机复验

```powershell
pwsh -NoProfile -File tools/psd/verify.ps1
```

2026-12-12，Windows x64 / Node 26.13.1：输出目录 `build/psd-e6581d405fd64720a163e1b571aee43b/`。测试将两份实际二进制 PSD 写入磁盘：独立构造的 RAW 双像素文档，以及 ag-psd 编码的 64×48 RLE 分组文档（中文层名、负坐标、隐藏父组、半透明按钮）。校验像素、ID、写入数 2 → 0 → 1、未修改文件时间、同名缓存修复、锁和链接拒绝，14 种坏输入均保留最后一次清单。解释器与原生各通过 2 个常规测试和 1 个实文件消费测试，native unsupported 为 0。尚未覆盖实际设计师提交的复杂 PSD 或真机 GPU 渲染。
