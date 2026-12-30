# wang-tiled

Tiled JSON map loader in pure Wang for 2D engines and editors. Canonical package entry `src/Lib.wang`; use PascalCase alias `Tiled`. Wang 1.0.11 and BlackEngine >=0.5.0 are declared. Independent synthetic fixtures only; no GUI/provider claim.

- Reads map metadata (`width`, `height`, `tilewidth`, `tileheight`, `orientation`, `renderorder`, `infinite`).
- Parses `tilelayer` data into `List<int32>` GIDs: JSON tile arrays, JSON CSV strings, and TMX CSV or inline XML `<tile gid/>` data.
- Parses `objectgroup` objects (`id`, `name`, `type` or Tiled 1.9 `class`, `x`, `y`, `width`, `height`, `point`).
- `Parse` auto-detects format: `<...>` is treated as TMX/XML, otherwise as Tiled JSON. `TileGid` bounds-checks tile coordinates and missing data, returning `-1` instead of crashing; missing fields use safe defaults.

Limits: common TMX subset only — no external `.tsx`/embedded `<tileset>` image or terrain parsing, no base64 (de)compression layer data, no chunked infinite maps, no animation/terrain/property metadata; unsupported elements are skipped and their data left empty.

Current official Mac ARM64 CWANG=0 qualification: strict ownership, four independent pure tests plus the linked Dungeon2D Tiled test, Source/WBC/native all pass. Other engine consumers retain their existing integration scope; full engine graph not implied.
