# Tilemap

实现：`src/game/Tilemap.wang`。状态口径见 `docs/unity-parity.md`。

## 1. 模型

| 对象 | 内容 |
|---|---|
| `Tileset` | 瓦片尺寸 + 调色板（tile id 1..n 对应颜色） |
| `TilemapLayer` | 名字、宽高、`w*h` 的 tile id 网格、世界原点、可见性 |
| `Tilemap` | 一个 tileset + 多层（按层序绘制） |

坐标：y 向下（与 `Canvas.wang` 一致）。id 0 = 空。

## 2. 绘制与裁剪

`tilemap_draw_view(tm, batch, view)`：

- 只遍历与 `view` 相交的 cell 区间（floor 除法，负坐标正确）。
- 非空 tile 才 `batch_quad`，因此与其余 UI 合并为同一 draw call。
- 返回发出的 quad 数；隐藏层完全不遍历。
- 确定性：层序 → 行序，无钟表/随机。

## 3. 模块裁剪

tilemap 是叶子库：`src/main.wang` 不 import 它，所以 hub 产物里没有它的字节。使用方按需 import；不用就是零成本。`prune_modules` 的可达性裁剪天然覆盖这一点。

## 4. 验收

| 项 | 状态 | 证据 |
|---|---|---|
| 单元格读写 / 越界 / 填充 | done | `tests/Tilemap.test.wang` 5/5 |
| world → cell（含负坐标） | done | 同上 |
| 视口裁剪 quad 数 + 顶点数 | done | 同上 |
| 隐藏层零绘制 | done | 同上 |
| 双跑确定性 | done | 同上 |
| 解释器 + native AOT | done | 均通过 |
| Trail | done | `src/game/Trail.wang` + `tests/Trail.test.wang`；其他 2D 扩展按需另开 |