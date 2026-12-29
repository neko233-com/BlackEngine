# Wang 游戏资源库

一个 Wang 包可以同时提供代码和分组素材。代码通过应用的 `wang.toml` 引用，图片和声音用 `be library` 从本地包目录按组导入。可以选用已锁定并检出的 Git 包。资源命令不会联网，不会执行包内脚本，也不改项目的入口、场景和资产图。

Unreal 的 `.uasset`、`.umap`、`.uproject`，Unity 的 `.unitypackage` 和 Godot 的 `project.godot` 项目素材扫描见[美术资源导入](portable-art.md)。

## 先体验示例

在 BlackEngine 仓根用 PowerShell 7.7+ 执行。准备编译器和 [GUI 缓存](unified-editor.md#升级编辑器-gui-依赖) 后可离线运行。

```powershell
pwsh -NoProfile -File ./tools/preview-field-guide.ps1 -Interactive
```

示例创建临时 2D 工程，导入小地图和背包两组，在 Windows WGL 窗口中打开岛屿图鉴。点选标记或物品可查看所在地，左右方向键切换物品，滚轮和空格缩放，Esc 退出。不加 `-Interactive` 时自动检查选择和缩放逻辑并保存 `build/shots/ui-presets/guide.png`。查看[消费者代码](../packages/asset-library/examples/field-guide/src/main.wang)和[包依赖](../packages/asset-library/examples/field-guide/wang.toml)。

## 按需导入已有工程

```powershell
$game = Read-Host '已有 BlackEngine 工程目录'
$bank = './packages/ui-presets'
pwsh -NoProfile -File ./tools/be.ps1 library list $bank
pwsh -NoProfile -File ./tools/be.ps1 library verify $bank minimap
pwsh -NoProfile -File ./tools/be.ps1 library import $bank minimap $game
pwsh -NoProfile -File ./tools/be.ps1 library import $bank inventory $game
```

| 组 | 稳定 ID | 用途 |
| --- | --- | --- |
| minimap | terrain、select | 群岛地图 PNG 与选择提示音 WAV |
| inventory | items、select | 六格道具图集与同一提示音 |
| audio | select | 仅取声音 |

`list` 只读取包信息和组名。其余命令读取一个组的目录和该组引用的文件。小项目可以只建一个组，大工程可按区域、角色和关卡分组。单个目录上限 16 MiB、65536 条，组名清单上限 4 MiB。对每个不同源路径流式计算 SHA-256，同组别名不重复读取内容。首次导入需校验并复制，重复导入仍会验证原件和已存对象。

`import` 在 `assets/libraries/<包名>/` 中按内容摘要和扩展名存放对象，相同包内多个组可共享字节。最后原子替换该组的 `<组名>.tsv`。相同内容保留旧索引。原文件、已有对象或路径不合规时停止，修正输入后可重试。未引用的旧文件会保留，清理前须检查所有组和项目的直接引用。导入结果 JSON 含相对路径、条目数、复制数量与复用数量。包名是项目内的命名空间，同名包更新会替换同名组。

## Wang 使用

将 [asset-library](../packages/asset-library/wang.toml) 作为路径依赖，别名用 `lib`。运行时以工程为工作目录，传相对目录 `"."`。Wang 的文件访问范围受宿主限制。如果宿主已经读取了索引，可用 `lib.Read(g,root,name,group,text)` 解析文本。

```wang
import lib;
@Version("1")

fn main(){
    const g=lib.Create();
    Assert(lib.Load(g,".","blackengine-ui-presets","minimap"));
    Io.Println(lib.Path(g,"terrain"));
    Io.Println(lib.Path(g,"select"));
    lib.Clear(g);
}
```

`lib.Path` 对未知 ID 返回空串。读取组只载入路径索引，失败时保留上一个组。务必先检查 `lib.Load` 的返回值。跨场景共享、预加载失败回退和最后一次释放见 [SceneAssets](scene-assets.md)。音频元数据示例见 [Inspect.wang](../packages/asset-library/examples/Inspect.wang)。游戏构建仍按各平台[资产图](asset-graph.md)和资源处理规则显式绑定，导入不会自动改写玩家首包或发布配置。

## 按预览结果导入

直接调用 `tools/asset-library.ps1` 时，verify 和 import 可加 `-RequireGuid`，只接受带侧车的 GUID 引用。import 的可选 `-ExpectedIndexSha256` 接收 64 位小写十六进制摘要。导入器在包写锁内计算待生成的 WAL1 索引摘要，匹配后才开始复制对象。摘要对应候选索引的无 BOM UTF-8 字节，换行用 LF。它不代表先前安装的版本号。

[ChronoArena](../examples/ChronoArena/EnemyData.md) 在临时目录导入候选组，并从项目入口显式运行玩家校验。通用导入器只读数据，不执行包代码。单个索引的原子替换保证读者看到一整组内容。源文件仍由编辑工具分别保存。

## 制作自己的素材包

1. 在 Wang 包的 `wang.toml` 的 `[package]` 下用双引号设置 `name`、`version` 和代码入口。使用三段版本号，可带预发布后缀。名称、组名和素材 ID 均以小写英文字母开头，之后可含小写字母、数字、连字符和下划线，最多 64 个字符，避开 Windows 设备名。
2. 参考 [wang.assets.json](../packages/ui-presets/wang.assets.json) 声明组名。每个组在 `assets/<组名>.catalog.json` 写一个数组，包含稳定的 `id`、相对 `assets/` 的 `file` 和小写 `sha256`。参考 [minimap 组](../packages/ui-presets/assets/minimap.catalog.json)。二进制文件可用 `(Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash.ToLowerInvariant()` 取得摘要。
3. 使用相对路径和正斜线，或用 `guid:<32位小写 UUIDv4>` 引用带侧车的资产。不允许链接、绝对路径、父目录或重复 ID。可存放 png、jpg、jpeg、webp、bmp、ogg、wav、flac、mp3、glb、betex、asset。扩展名只标识存储类型，解码器支持范围按实际消费端确认。仅使用有权分发且来源可信的素材和包，摘要用于检测内容变化。参见 [ChronoArena 配置导入与运行时校验](../examples/ChronoArena/EnemyData.md)。
4. 先用 `verify` 校验，再导入。按需组合 [UI 预设](ui-presets.md)和 [2D Shader](shader2d.md)。

回归命令为 `pwsh -NoProfile -File ./tools/test-asset-library.ps1`。大目录用例包含 8192 个组名、一个实际目录和 4096 个共享同一 WAV 的别名，可分别验证按组读取和去重。
