# PSD → Wang 预制体

[implemented] 在构建机上读取分层 PSD，生成可读的层级文件和去重的透明 PNG。Wang 的 `src/editor/psd_prefab.wang` 将它转换成 `scene/prefab.wang` 的真实 `Prefab`，用于实例化和热替换。游戏端不需要 Node、浏览器或 Photoshop。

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
import "editor/psd_prefab.wang" as psd;
import "scene/prefab.wang" as pref;
import "core/scene.wang" as scene;
import "assets/manager.wang" as assets;

@Version("1")
fn main() {
    const doc = psd.load("build/ui/menu");
    if (doc.error.Len() > 0) { Panic(doc.error); }
    const world = scene.scene_new();
    const manager = assets.manager_new();
    const instance = pref.prefab_instantiate(doc.prefab, world, manager, 100);
    const next = psd.load("build/ui/menu");
    if (next.error.Len() == 0) {
        pref.prefab_apply(next.prefab, instance, world, manager);
    }
}
```

`psd.parse(text, asset_root)` 适用于已读到内存的清单。`Document.layers` 保留父子关系、原始边界、局部可见性及计算后的 effective_visible。每个像素层按原 ID 生成一个带 UV、资产路径和可见性的 XY 平面；画布中心为原点，X 向右，Y 向上，1 单位等于 1 像素，Z 为堆叠次序。组只保存层级，不额外生成几何，也不把 ID 压入嵌套命名空间。当前 AssetManager 管理路径引用；**不代表**通用 3D Player 已能解码这些 PNG 并复刻 Photoshop 的合成画面。解析清单不替代对外部图片的内容校验。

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
