# wang-tiled

Tiled JSON map loader in pure Wang for 2D engines and editors.

- Reads map metadata (`width`, `height`, `tilewidth`, `tileheight`, `orientation`, `renderorder`, `infinite`).
- Parses `tilelayer` data into `List<int32>` GIDs: JSON tile arrays, JSON CSV strings, and TMX CSV or inline XML `<tile gid/>` data.
- Parses `objectgroup` objects (`id`, `name`, `type` or Tiled 1.9 `class`, `x`, `y`, `width`, `height`, `point`).
- `Parse` auto-detects format: `<...>` is treated as TMX/XML, otherwise as Tiled JSON. `TileGid` bounds-checks tile coordinates and missing data, returning `-1` instead of crashing; missing fields use safe defaults.

Limits: common TMX subset only — no external `.tsx`/embedded `<tileset>` image or terrain parsing, no base64 (de)compression layer data, no chunked infinite maps, no animation/terrain/property metadata; unsupported elements are skipped and their data left empty.
