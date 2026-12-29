# 游戏界面预设

[blackengine-ui-presets](../packages/ui-presets/wang.toml) 提供小地图、生命与能量条、稀疏背包和可选的 RGB8 绘制函数。库入口 [Presets.wang](../packages/ui-presets/src/Presets.wang) 不依赖窗口、文件系统或其他包。应用持有各组件的状态，可以直接读取可见范围和投影位置，交给自己的渲染器。

## 在应用中使用

下面假设应用放在仓库根目录的直接子目录。其他位置按应用自己的 `wang.toml` 调整相对路径。

```toml
[dependencies]
ui = { path = "../packages/ui-presets" }
```

```wang
import ui;
@Version("1")

@Test
fn TrackQuest(){
    const m=ui.Minimap(8192,8192,128);
    Assert(m.ok);
    Assert(ui.Mark(m,41,2,4096,4096));
    Assert(ui.View(m,20,60,256,256,4096,4096,4000));
    AssertEq(ui.Query(m),1);
    const marker=m.markers.Get(m.visible.Get(0));
    AssertEq(marker.id,41);
    AssertEq(ui.Pick(m,148,188,4),41);
    Assert(ui.Filter(m,2,false));
    AssertEq(ui.Query(m),0);
}
```

## 小地图与标记

1. `Minimap(worldW,worldH,cellSize)` 按世界单位分桶。世界从左上角 (0,0) 开始，右、下界不包含在内。尺寸为 1 至 10⁹ 的整数，最多 1,048,576 个桶。若 `ok` 为 false，请检查尺寸或增大分桶边长。
2. `Mark(m,id,kind,worldX,worldY)` 使用稳定的正整数 ID。重复传入同一 ID 会移动标记并更新类别。`Unmark(m,id)` 删除并回收槽位。`Filter(m,kind,enabled)` 切换类别 0 至 31。可通过 `m.colors.Set(类别索引,0xRRGGBB)` 配置颜色。
3. `View(m,x,y,w,h,centerX,centerY,zoom)` 的前四个数是屏幕像素，中心是世界坐标。缩放值 1000 显示全图，4000 放大四倍，最大 1000000。靠近边缘时自动限制取景区。地图贴图分别铺满两轴，如需保持比例，应由应用按世界宽高比设置视口。
4. `Query(m)` 刷新 `m.visible:List<int32>`。原先列表直接保存 `Marker`，现在保存槽位索引。用 `const p=m.markers.Get(m.visible.Get(i));` 获取当前投影。标记的 `wx/wy` 为世界坐标，`x/y` 为屏幕坐标。只扫描取景区相交的桶，`visited` 与 `scanned` 记录上次计算的桶数和候选点数。跨帧追踪只保留 `p.id`。移动、增删标记、筛选、修改视口或重建地图后重新查询，旧索引可能被其他标记复用。全图模式会扫描所有桶，高密度热点仍需遍历对应桶中的全部标记。
5. `WorldX(m,x)` 和 `WorldY(m,y)` 将像素映射回世界坐标，越界返回 -1。`Pick(m,x,y,radius)` 在可见列表中按像素距离取最近标记，同距选较小 ID，未命中返回 0。

## 状态条与背包

- `Hud(hp,maxHp,energy,maxEnergy)` 创建状态，两项上限必须为正。`Update(h,hp,energy)` 将数值限制到合法区间。生命值降至 25% 及以下时 `low` 为真。`Decay(h,amount)` 每次按指定生命值单位缩短伤害残影。应用自行控制动画步进。
- `Inventory(count,columns,cell)` 建立网格，最多十亿个逻辑格，仅存放有道具的槽位。`Scroll(b,x,y,h,offset)` 以像素设置位置、可视高度和滚动偏移。只需渲染 `[b.first,b.end)`，包括首尾露出一部分的行。用 `ItemAt(b,x,y)` 命中，空白尾格和界外返回 -1。调用 `Focus(b,index)` 选中并滚动到该格。
- `Put(b,index,item,icon,count,max)` 写入或覆盖一格。格号和图标从 0 开始，物品 ID 必须为正。`Transfer(b,from,to,amount)` 可分堆、按容量合并同类物品，或在整堆移动时交换不同物品，返回实际转移量。读取前先检查 `b.slots.Has(index)`。应用负责业务校验和存档。

## 资源与示例

要在窗口中试用地图、点选标记并切换物品，请运行 `pwsh -NoProfile -File ./tools/preview-field-guide.ps1 -Interactive`。资源通过 [Wang 游戏资源库](asset-library.md) 按组导入。

`ui.Surface(img.w,img.h,img.rgb)` 原先共享输入像素，现在先校验正尺寸、十亿上限和 RGB8 长度，再独立复制一次。每个像素使用三个 `int64` 分量。无效输入返回 `ok=false`、空缓冲。每帧复用这个对象并从 `dst.rgb` 读取绘制结果，原图与画布互不影响。

已有帧缓冲可在图像所有者的同一局部作用域内直接创建零拷贝画布。源贴图和目标画布要分开，不要将局部包装对象返回或交给更长寿命的对象。示例见 [Preview.wang](../packages/ui-presets/examples/Preview.wang)。

```wang
const img=image.ImageNew(640,360);
const dst=new ui.Surface{ok:img.rgb.Len()==img.w*img.h*3,w:img.w,h:img.h,rgb:img.rgb};
const h=ui.Hud(94,100,46,80);
Assert(ui.PaintHud(dst,h,326,88,280,11,29));
```

| 调用 | 资源或效果 |
| --- | --- |
| `PaintMap(dst,m,texture)` | [terrain.png](../packages/ui-presets/assets/art/terrain.png) 为 256×256 群岛地图，按视口采样并绘制标记。 |
| `PaintHud(dst,h,x,y,w,barHeight,gap)` | 两条带间距的水平状态条，包含低生命值变色和受击残影。 |
| `PaintBag(dst,b,icons)` | [items.png](../packages/ui-presets/assets/art/items.png) 为 6 个 24×24 方形图标的横向图集，依次为晶石、药剂、钥匙、草药、地图、剑。只采样可见格，数量文字由应用绘制。 |
| 选中反馈 | [select.wav](../packages/ui-presets/assets/audio/select.wav) 为 48 kHz 单声道 PCM16 提示音，时长 160 ms。由应用在确认选中后播放。 |

资源清单见 [wang.assets.json](../packages/ui-presets/wang.assets.json)。可分别选择 minimap、inventory、audio 组。示例在内存中调用 [原始绘图代码](../packages/ui-presets/examples/Art.wang)，验证脚本另用 [生成器](../packages/ui-presets/examples/Generate.wang) 在临时目录重建三份资源，逐个核对 SHA-256。

## 本地验证

组件通过独立所有权检查和 VM、native 各 8 项，包含槽位回收、背包交换、独立缓冲与局部共享画布。跨包使用见[临时项目](optional-packages.md)。

再次检查示例时，[Preview.wang](../packages/ui-presets/examples/Preview.wang) 的 9 个模块所有权检查通过。[图鉴窗口](../packages/asset-library/examples/field-guide/src/main.wang) 和[无窗口回放](../packages/asset-library/examples/field-guide/tests/Guide.test.wang) 共用 [Guide.wang](../packages/asset-library/examples/field-guide/src/Guide.wang) 的选中与投影逻辑。回放通过独立所有权检查、VM 和 native 各 2 项，覆盖地图点选、物品格间隙、方向键循环、滚轮和空格缩放。

图鉴完整入口仍被 [wang-gui v0.3.3](../packages/asset-library/examples/field-guide/wang.lock) 的 8 条 `E_BORROW_ESCAPE` 阻塞。其中 `dock.wang` 3 条，`retained.wang` 2 条，`viewport.wang`、`tracks.wang`、`text_flow.wang` 各 1 条。此轮未更改依赖、打开窗口或生成样图，未验证实际像素。已具备锁定 GUI 缓存时，在仓库根目录可分别复验。

```powershell
. ./scripts/guard.ps1
$wang = Get-Wang
$entry = 'packages/asset-library/examples/field-guide/tests/Guide.test.wang'
Invoke-BeProcess $wang @('check','packages/ui-presets/examples/Preview.wang','--ownership') 45
Invoke-BeProcess $wang @('check',$entry,'--ownership') 30
Invoke-BeProcess $wang @('test',$entry,'--strict','-j','1') 45
Invoke-BeProcess $wang @('test',$entry,'--strict','--native','-j','1') 60
Invoke-BeProcess $wang @('check','packages/asset-library/examples/field-guide/src/main.wang','--ownership') 45
```

以下入口用于后续完整绘制验证。

```powershell
pwsh -NoProfile -File ./tools/test-ui-presets.ps1
```

脚本执行 [组件测试](../packages/ui-presets/tests/Presets.test.wang) 的解释器与 native 两套回归，运行原生示例并校验代表像素和整帧哈希。预览保存在 `build/shots/ui-presets/expedition.png`。固定样本含 131072 个均匀分布的标记和一百万个逻辑背包格，16 倍视口扫描 512 点，筛选后可见 384 点。32 倍视口扫描 128 点，筛选后可见 96 点。这些是离线 CPU 绘制与数据查询结果。窗口交互、GPU 呈现、实际音频播放和移动设备未在此脚本中验证。
