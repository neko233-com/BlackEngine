# wang-obj

Wavefront OBJ geometry loader in pure Wang for editors, importers and runtime mesh tools.

- Parses `v`, `vt`, `vn` and `f`; positive and negative (relative) indices are resolved to zero-based values.
- Stores faces with per-corner `V`, `Vt`, `Vn` lists (`-1` when omitted) and converts to triangles with fan triangulation (`TriangulateIndices`, `TriangleCount`).
- Computes axis-aligned bounds (`BoundsMin`, `BoundsMax`) and safely returns zeros for empty models.
- Parses the common Wavefront MTL subset via `ParseMtl`: `newmtl`, `Ka`, `Kd`, `Ks` (3-component or greyscale), `Ns`, `d`, `illum`; unknown directives (texture maps, bump, reflection, ...) are ignored.
- Dedupes `usemtl` slots in the OBJ and reports them through `MaterialCount`; `o`, `g`, `s`, `mtllib` are skipped.

Limits: MTL texture maps / bump / reflection / transparency filters are not decoded; no smoothing-group normals, tangents or binary `.obj` variants; fan triangulation assumes convex polygons for rendering. `ObjInspect` (BlackEngine asset CLI) reads same-directory sibling `.mtl` files named by `mtllib`, reports parsed `materialData`/`mtlMaterials` plus `missingMtlFiles` and `undefinedMaterials` (referenced `usemtl` names absent from loaded MTL files); unsafe `mtllib` names (path separators, traversal, drive letters) are rejected.
