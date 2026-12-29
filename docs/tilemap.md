# 2D 卷轴地图

[Tilemap.wang](../src/game/Tilemap.wang) 与 UI 使用同一个 [BatchBuilder](../src/ui/Batch.wang)。地图从上往下计行，先画底层，再依次叠加前景。每个格子保存一个稳定 ID，0 表示空格。相机移动、动画换帧和点击重复图块都不会重写关卡数据。

## 搭建图层

```wang
const tiles = tm.TilesetNew(16, 16);
const water = tm.TilesetAdd(tiles, 0x3269ba);
const ripple = tm.TilesetAdd(tiles, 0x509dc4);
Assert(tm.TilesetAnimate(tiles, water, [water, ripple], [8, 4]));

const lake = tm.LayerNew("lake", 32, 6);
tm.LayerFill(lake, water);
lake.origin_y = 96.0;
Assert(tm.LayerScroll(lake, 0.5, 1.0, true, false));
const world = tm.TilemapNew(tiles);
tm.TilemapAddLayer(world, lake);
```

- `TilesetNew` 的宽高是世界单位。每个图块可使用不同分辨率的像素画。调用 `TilesetAddRgba(tiles, w, h, rgba)` 时，传入按行存储的直通 RGBA8 字节。尺寸或长度无效时返回 0，不消耗 ID。
- 像素画入库时合并每行同色连续像素，再合并上下相同的区段。透明区段不提交。适合低分辨率、颜色分区清晰的素材。色彩复杂的大图会产生较多四边形，预算以实际提交数为准。
- `TilesetAnimate` 按帧复制 ID 和正整数持续 tick 数，循环播放。帧 ID 直接选择原始图案，避免嵌套播放。帧 0 可做闪烁停顿。传入两个空列表可取消动画。非法数据保持原有动画。
- `LayerScroll` 分别设置横纵视差系数和是否平铺。1 与世界同步，0 固定在视口中，负数反向移动。层原点相对世界零点生效。关闭平铺后，边界外没有图块。

## 渲染与拾取

```wang
world.tick = fixedTick;
batch.BatchBegin(builder);
const quads = tm.TilemapDrawCamera(world, builder, view, viewport);
const calls = batch.BatchPrepare(builder);
```

`view` 是世界区域，`viewport` 是屏幕矩形。视口裁剪和非整数缩放共用取整后的像素边界。缩得很小时，绘制和拾取都会跳过投影宽度或高度为 0 的格子。隐藏层不参与两者。编辑器网格预览另用 `TilemapDrawView`，保留一像素间隔和原始地图边界。

在同一 tick 和相机下复用一个 `TileHit`。调用 `TilemapPickCamera(world, view, viewport, x, y, hit)` 时，传入屏幕坐标。最上层的非透明像素优先。重复显示的图块返回同一个源格坐标和逻辑 ID。通过 `TilesetFrame(tiles, hit.id, world.tick)` 可查询当前绘制图案。未命中时，层号与坐标均为 -1，ID 为 0。世界坐标查询 `WorldToCellX/Y` 和 `LayerGet` 始终针对原始格子。

`TilemapDrawCamera` 返回提交的四边形数。相同图集和混合方式的连续四边形可合并为一次绘制。使用 [CanvasCompositeGL](../src/graphics/CanvasCompositeGL.wang) 时，把地图和手工叠加层追加到 `CanvasSystem.batch`，完成 `BatchPrepare` 后在创建合成器的当前上下文调用 `DrawPrepared(true)` 绘制到离屏目标。普通 `Draw` 仍会先从 UI 树重建批次。软件参考路径调用 `BatchReplay`。两者都无需读取时钟。

## 验证

```sh
wang run tools/be.wang -- impact src/game/Tilemap.wang src/graphics/CanvasCompositeGL.wang
wang run tools/be.wang -- test Tilemap TilemapComposite
```

[地图测试](../tests/Tilemap.test.wang) 覆盖负世界坐标、缩放裁剪、跨周期滚动、动画回放、透明拾取和批次复用。[批次测试](../tests/TilemapComposite.test.wang) 在无窗口环境校验预处理状态、索引区间和资源绑定。GPU 读回需要单独验证。
