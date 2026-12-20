# wang-aseprite

ASEprite `.ase` / `.aseprite` binary sprite loader in pure Wang:

- `Parse(data: bytes) -> Document`: 128-byte header, frames, layers (`0x2004`), cels (`0x2005`: raw, zlib-compressed, linked and tilemap), tags (`0x2018`), indexed palette (`0x2019`) and slices (`0x2022`).
- Tilemap cels (type 3): width/height in tiles, bitsPerTile, tile ID mask and X/Y/diagonal flip masks; compressed tile words decoded into `Cel.Tiles` (`Tile{ID,XFlip,YFlip,DiagonalFlip}`), `TilesOk`.
- `CompositeFrame(doc, frameIndex) -> Composite`: RGBA8 compositing in layer order with layer blend modes (separable set below), visibility/opacity, 8/16/32-bit pixels, linked-cel resolution and canvas clipping (tilemap layers are skipped until host tileset lookup).
- `TagByName(doc, name) -> Tag`.

`CompositeFrame` supports Aseprite separable blend modes: normal, multiply, screen, overlay, darken, lighten, color dodge, color burn, hard light, soft light, difference, exclusion, addition, subtract and divide; HSL modes (12-15) return `unsupported_blend_mode` instead of silently falling back. `BlendChannel` / `BlendModeSupported` are exported for host-side compositors. Tilemap cels expose tile IDs/flip flags but tileset image lookup stays host-side. No file I/O, no grayscale color profile handling.
