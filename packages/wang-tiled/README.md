# wang-tiled

Tiled JSON map loader in pure Wang for 2D engines and editors.

- Reads map metadata (`width`, `height`, `tilewidth`, `tileheight`, `orientation`, `infinite`).
- Parses `tilelayer` data arrays into `List<int32>` GIDs and `objectgroup` objects (`id`, `name`, `type` or Tiled 1.9 `class`, `x`, `y`, `width`, `height`, `point`).
- `TileGid` bounds-checks tile coordinates and missing data, returning `-1` instead of crashing; missing fields use safe defaults.

Limits: JSON tile arrays only (no TMX/XML, no external `.tsx` tilesets, no chunked infinite maps, no animation/terrain metadata).
