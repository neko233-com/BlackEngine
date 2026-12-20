# ASEprite 资产导入

`packages/wang-aseprite` 是官方 `neko233-com/wang-aseprite` v0.3.0 的 vendored 副本（纯 Wang，依赖内建 `binary`/`zlib` 包），支持 `.aseprite` 的帧/图层/cel/tag/调色板/slice 解析、tilemap cel flip flags，以及 separable blend mode 合成。

离线导入工具：`src/tools/AsepriteImport.wang`

```bash
wang build-bin src/tools/AsepriteImport.wang -o build/aseprite-import
./build/aseprite-import/blackengine input.aseprite output.png 0
```

- 参数：`<input.aseprite> <output.png> [frame]`，frame 缺省 0。
- 输出：按帧合成的 RGBA8 PNG（`core/Png.wang` 编码），标准输出打印 `OK WxH frames=N layers=M`。
- 解析失败/不支持帧返回非零退出码。
- 测试：`tests/AsepritePackage.test.wang`（VM + native 1/1）。
