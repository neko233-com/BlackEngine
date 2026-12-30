# BlackEngine-Dungeon2D

一个纯 Wang、无外部依赖的单层地下城包。每关有起点、钥匙、门和出口。既可以给种子生成房间与走廊，也可以导入手工编辑的规则图层。两种地图都要通过同一套通关校验才可生成玩家。

## Wang 1.0.11 / BlackEngine 0.5.0 迁移阶段

当前已用官方 Wang 1.0.11（Mac ARM64，CWANG=0）实际验证核心纯逻辑。
包入口和下列两个文件严格所有权检查均为 0 个诊断：

- `tests/Dungeon2D.test.wang`：4 个原有用例。
- `tests/Generate.test.wang`：2 个原有用例。

两组共 6 个用例在 Source VM、WBC、Native 各全部通过，无跳过、无不支持。
复现时从包根目录逐个文件运行，不能把旧联测的状态算进本次验收：

```sh
CWANG=0 wang check . --ownership --json
CWANG=0 wang test tests/Dungeon2D.test.wang --strict -j 1
CWANG=0 wang test tests/Generate.test.wang --strict -j 1
```

同样的两个文件可分别加 `--wbc` 或 `--native` 验证。两个导入别名由官方
语义重构工具精确迁移为 `Dungeon2D`，生成、寻路、校验及断言逻辑不变。
Tiled 跨包联测、Atlas 静帧、可见 GUI demo 仍待完整依赖图迁移和实测。
下列 GUI/demo/旧版测试记录均为历史功能说明，不能视为当前工具链或物理
设备验收。

## 直接试玩 Midnight Survey（历史入口，当前版本未验证）

[原生 demo](demo/main.wang) 把三个种子 233、808、1441 串成一趟探险，与编辑器共用同一个 wang-gui 稳定版标签和提交。保留引擎仓的原有相对目录。从仓库根目录用 pwsh 7 和已准备的 GUI 缓存运行。默认启动参数 `--smoke` 只走逻辑回放，以下例子显式选择 `--play`。

```powershell
. ./scripts/guard.ps1
$w = Get-Wang
$env:WANG_HOME = (Get-Item examples/ChronoArena/build/wang-home).FullName
$demo = (Get-Item packages/BlackEngine-Dungeon2D/demo).FullName
$run = New-BeRunCache
try {
    Push-Location $demo
    try {
        $app = Invoke-BeBuildBin -Wang $w -Entry main.wang -Root $demo -OutDir "$($run.FullName)/out" -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 120 -SlotWaitSeconds 30
        Invoke-BeProcess $app.Exe.FullName @('--play') 600 -SlotWaitSeconds 25
    } finally { Pop-Location }
} finally { Close-BeRunCache $run }
```

| 按键 | 行为 |
| --- | --- |
| WASD 或方向键 | 每个方向事件前进一格。沿金色标记先拿琥珀钥匙，再到紫色出口。 |
| Enter | 到达出口后下楼。第三层通关后重新开始探险。 |
| R | 从当前楼层入口重新出发。 |
| K / L | 保存或恢复本次运行的一个检查点。可跨楼层恢复，重开本层不会覆盖检查点。 |
| Esc | 退出并丢弃局内检查点。示例命令的进程守护上限是 600 秒。 |

[探险状态](demo/Expedition.wang) 只记录当前楼层成功移动的方向。恢复时核对版本、楼层、地图哈希与记录摘要，再用原始移动规则重演，全部通过后才替换当前地图和玩家。第 4096 步仍能保存，此后可继续玩，覆盖存档会被拒绝，原有检查点仍能恢复。记录只在内存中，摘要用于发现损坏，不提供防作弊保证。

[航图](demo/Survey.wang) 复用 Atlas 的图纸、房间描边、罗盘、图标和坐标。地图或钥匙状态变化才重建底图纹理。玩家移动使用独立的 85 毫秒视觉插值，游戏只按格判断。默认请求 1920×1080 横屏客户区，系统限制窗口大小或手动缩放时，游玩模式将原生全高清航图、路线与提示区等比居中适配，键盘操作保持有效。`--proof-hd` 仍要求实际客户区为 1920×1080。

## 接入项目

在与本包同级的项目中声明相对路径。根据实际的 `wang.toml` 所在位置调整。

```toml
[dependencies]
Dungeon2D = { path = "../BlackEngine-Dungeon2D" }
```

```wang
import Dungeon2D;
@Version("1")

@Test
fn WalkToKey(){
    const settings=Dungeon2D.Defaults();
    settings.seed=808;
    const floor=Dungeon2D.Generate(settings);
    if (!floor.ok) {Panic(floor.error);}
    const player=Dungeon2D.Spawn(floor);
    const path=floor.Path(player.cell,floor.key,player.hasKey);
    var i:int32=1;
    while (i<path.Len()) {
        const to=path.Get(i);
        const dx=to%floor.width-player.cell%floor.width;
        const dy=to/floor.width-player.cell/floor.width;
        Assert(player.Move(floor,dx,dy));i+=1;
    }
    Assert(player.hasKey);
}
```

运行时每个逻辑步把一次上下左右输入传给 `player.Move(floor,dx,dy)`。越墙、斜走、跨格和未拿钥匙穿门都会返回 `false`，不会消耗步数。拾取钥匙后门永久解锁，抵达出口时 `escaped` 变为真，之后不再移动。新一局重新 `Spawn`。一个只读地图可以服务多个独立玩家。

## 编辑规则

| 字段 | 默认值 | 要求 |
| --- | --- | --- |
| `seed` | 233 | 0 到 2147483645 |
| `cols`、`rows` | 5、3 | 每边 2 到 8 个房间 |
| `span` | 11 | 相邻房间中心间距，7 到 21 的奇数 |
| `minSize`、`maxSize` | 5、7 | 房间宽高下限和上限，均为奇数，3 ≤ minSize ≤ maxSize ≤ span − 4 |

生成宽高分别是 `cols × span`、`rows × span`，每边最多 128 格。生成器只使用局部整数状态。每个 `Room` 提供行优先的 `id`、左上角 `x,y`、`width,height` 和 `center` 格编号。根房间的 `parent=-1`、`depth=0`，其他房间用父 ID 与深度表示房间树。出口在最深的叶子，门切断通往它的走廊。钥匙优先放在出口路径以外的房间，单链时放在出口的父房间。

### 手工绘制

创建有限、正交的 Tiled 地图，单独画一层规则。每种特殊标记必须有且仅有一格。使用以下原始 GID，不传翻转标志或图集偏移。美术层可以另行选择纹理和图块大小。

| GID | 0 | 1 | 2 | 3 | 4 | 5 |
| --- | --- | --- | --- | --- | --- | --- |
| 用途 | 墙或空白 | 通道 | 起点 | 钥匙 | 门 | 出口 |

`FromTiles(width:int64,height:int64,gids:List<int32>)` 接受每边 3 到 128 格的行优先矩形，要求外圈封闭。调用时复制数据，成功后不保留源图层引用。手绘层的 `rooms` 为空。实际 [wang-tiled 联测](tests/Tiled.test.wang)用 `Dungeon2D.FromTiles(layer.Width,layer.Height,layer.Data)` 接入。项目需先检查地图方向、有限范围和目标图层，具体可读格式见 [wang-tiled](../wang-tiled/README.md)。

### 路径和诊断

- 原点在左上角，格编号为 `y*width+x`。越界 `Tile(x,y)` 返回 -1。`CanEnter(cell,unlocked)` 供输入预览或 AI 判断。
- `Path(origin,target,unlocked)` 用上、右、下、左顺序广度优先搜索，返回含两端的最短路径。不可达时返回空列表。单次查询保持传入的门状态，经过钥匙不会自动解锁。完整通关先查起点到钥匙，再查钥匙到出口。
- 构造时自动检查标记和连通性。锁门时必须能到钥匙且不能到出口，开门后所有可走格都必须连通。`Check()` 可对已发布的只读地图重做连通检查。错误时 `ok=false`、`error` 给出原因，`Spawn` 拒绝无效地图。编辑预览应只在新地图成功时替换旧地图。
- 生成配置错误包括 `invalid_seed`、`invalid_grid`、`invalid_span`、`invalid_room_size` 和 `grid_limit`。导入结构错误包括 `invalid_dimensions`、`tile_count`、`invalid_tile`、`open_border` 或标记缺失与重复。进度错误为 `key_unreachable`、`door_bypass`、`exit_unreachable`、`disconnected_floor`。
- 最多 64 间房、16384 格。移动不分配寻路缓冲。构图检查和每次寻路需要与格数成正比的时间和临时存储，建议只在目标或门状态变化时重新计算。地图 `Hash()` 是宽、高和格值的回放校验值，玩家进度另存。

## 运行与复测

从 BlackEngine 根目录用 pwsh 7 执行。以下仅测本包及其 Tiled 调用示例。

```powershell
. ./scripts/guard.ps1
$w=Get-Wang
$cache=Join-Path $PWD "build/native-tests"
Push-Location packages/BlackEngine-Dungeon2D
try {
    foreach ($unit in @("Dungeon2D","Generate","Tiled")) {
        $test="tests/$unit.test.wang"
        Invoke-BeProcess $w @("check",$test,"--ownership") 50
        Invoke-BeProcess $w @("test",$test,"--strict") 90
        Invoke-BeProcess $w @("test",$test,"--strict","--native","--native-cache-dir",$cache) 90
    }
    Invoke-BeProcess $w @("run","examples/Play.wang") 50
    $run=New-BeRunCache
    try {
        $app=Invoke-BeBuildBin $w "examples/Play.wang" $run.FullName -ExtraArgs @("--backend","native","--no-plugins") -TimeoutSeconds 90
        Invoke-BeProcess $app.Exe.FullName @() 30
        Invoke-BeProcess $app.Exe.FullName @("WWWWASD") 30
    } finally { Close-BeRunCache $run }
} finally { Pop-Location }
```

[Play](examples/Play.wang) 无参数会自动寻路，传一串大写 WASD 可回放指定动作，上限 4096 步。macOS 本地 VM 和 native 各通过 7 个用例。默认地图哈希 645041107，起点 929，钥匙 280，门 1160，出口 885。两端自动路线均用 176 步。原生回放 `WWWWASD` 成功 5 步、受阻 2 次，停在格 764。

[Atlas](examples/Atlas.wang) 是独立的全高清静帧入口。使用相同的 `Invoke-BeBuildBin` 命令，把入口换成 `examples/Atlas.wang`，原生程序传一个尚不存在的 PNG 输出路径和可选步数 0 到 176，例如 `@($newImagePath,"24")`。它按地图的实际房间和走廊绘制 1920×1080 航图。青色罗盘为玩家，琥珀色为钥匙，珊瑚色为门，紫色为出口。此入口只适配生成地图，最大 55×33 格。原 1280×720 版本曾输出第 24 步的离线帧，`frame_hash=-4277451645037062`。

新增 demo 的测试与构建分开执行。以下检查不打开窗口。

```powershell
. ./scripts/guard.ps1
$w = Get-Wang
$env:WANG_HOME = (Get-Item examples/ChronoArena/build/wang-home).FullName
$demo = 'packages/BlackEngine-Dungeon2D/demo'
$test = "$demo/Expedition.test.wang"
Invoke-BeProcess $w @('check',$test,'--ownership') 60
Invoke-BeProcess $w @('test',$test,'--strict','-j','1') 75
Invoke-BeProcess $w @('test',$test,'--strict','--native','-j','1') 75
Invoke-BeProcess $w @('check',"$demo/main.wang",'--ownership') 60
```

在上方试玩命令中改用 `Invoke-BeProcess $app.Exe.FullName @('--smoke') 25` 可核对无窗口原生回放。改用 `Invoke-BeProcess $app.Exe.FullName @('--proof-hd','survey.png') 25` 可在当前目录留下一个新的本窗口 PNG，目标文件已存在时拒绝。两者通过与键盘相同的 `Input` 方法送入逻辑按键，在第一层拿钥匙、保存、重开、恢复、176 步通关，第二层前进 24 步。验收入口只对第二层取一张画面。

macOS Apple M4 实测 [4 个用例](demo/Expedition.test.wang) 在 VM / native 分别通过，demo 24 模块严格所有权检查通过。原生回放第二层 `digest=165432782 steps=24 cell=894 hasKey=false saved=true`。全高清投影与 1920×953 客户区适配测试已在 VM / native 通过，1920×1080 出图与窗口回读未验证。此前窗口验收在第 11 帧读取 1280×720 后备缓冲，921600 个非黑像素，金色阈值命中 11697 个，青色 14288 个，输出 RGBA8 的 CRC32 为 3861020314。已检查 PNG 的路线、玩家与上下提示栏。实体键盘、长时间帧率、实际显示、Windows、Linux 和移动设备未验证。每层只有单格角色和一把永久钥匙，不包含连续碰撞、多人相互阻挡或跨进程存档。
