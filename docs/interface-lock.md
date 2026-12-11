# BlackEngine — interface lock & lane ownership

Frozen contract for parallel lanes. **Do not change a signature here without editing this file in the same commit.**

Status labels are mandatory on every capability claim:
`[implemented]` (runs on this machine, command in the report) · `[partial]` (runs with a named limit) ·
`[planned]` (designed, absent) · `[blocked]` (implemented up to a missing Wang/OS capability — always name it).

## 1. Measured facts (2026-12-10, this machine)

| Fact | Number | Consequence |
|---|---|---|
| Native AOT loop (`build-bin --backend native`) | ~300 M simple ops/s | simulation + rasterizer in Wang is viable |
| Interpreter (`wang run`) | ~0.33 M ops/s | ~900× slower, tests must stay tiny |
| `image.clear` 640×360 | 5 ms | full-clear every frame is fine |
| `image.plot` 230 400 px | 5 ms (~46 M px/s) | 640×360 stills, 320×180 for animation |
| PPM dump 640×360 | 394 ms | large text dumps are slow; PNG hex needs `List.join` in AOT |

AOT gaps found while building this kernel (owned by the `wang` lane, not by engine lanes):
`Math.Sqrt/sin/cos/...`, `List.join`, and quadratic string `+` on multi-KB strings.

## 2. Language gotchas — every lane hits these

- No `const`. Top-level `let NAME: T = ...;` is the global form.
- No bitwise `^ & | << >>`. Masks go through `png.xor32` / arithmetic (`%`, `/\`, `*`, `/`).
- No `match`, no `enum`, no `trait`, no `null`. `if` / `else if` only.
- `(expr) as T` is rejected. Bind to a local, then cast: `let n = x + y; let i = n as int32;`
- List index is `int32`: `list.Get(i as int32)`; builder is `List.New()`; append is `push`.
- List has no `add`; string has no `byte_at`.
- Methods take no receiver parameter; `self` is implicit (`pub fn area() -> float64 { return self.w; }`).
- `@version("1")` must come **after** all `import` lines.
- String literals have no `\"` escape inside interpolation — bind first.
- `import "relative/path.wang" as alias;` resolves **relative to the importing file**, so a file in
  `src/core/` imports its sibling as `import "png.wang" as png;`.
- Integer division truncates toward zero; keep depth/hash math non-negative.

## 3. Module map & ownership (one writer per file)

```
src/core/png.wang        [LOCKED][done by integrator]  PNG encoder, xor32, write_png, encode
src/core/image.wang      [LOCKED][done by integrator]  Image, pack_rgb, plot, blend, fill_rect, save_png, save_ppm, frame_hash
src/core/bmath.wang      lane CORE     Vec2/Vec3/Vec4/Quat/Mat4 + scalar helpers
src/core/scene.wang      lane CORE     Transform/Entity/Mesh/Material/Light/Camera/Scene
src/render/raster.wang   lane RENDER   triangle raster, z-buffer, backface cull, line/quad helpers
src/render/shade.wang    lane RENDER   directional + ambient + specular shading
src/render/shadow.wang   lane RENDER   light-space depth pass + shadow lookup
src/render/pipeline.wang lane RENDER   render_scene(scene, camera, image) -> RenderStats
src/render/backend.wang  lane RENDER   backend registry: soft | vulkan | metal | webgpu（d3d12 已移除）
src/ui/text.wang         lane UI       built-in 5x7 bitmap font, glyph coverage ASCII 32..126
src/ui/atlas.wang        lane UI       atlas packing + uv rects + glyph lookup
src/ui/batch.wang        lane UI       dirty-flag batch builder, draw-call merge, stats
src/ui/event.wang        lane UI       hit testing, pointer dispatch, hover/press/click
src/ui/canvas.wang       lane UI       Canvas + RectTransform anchors + layout groups
src/ui/widgets.wang      lane UI       Image/Text/Button/Panel widgets over batch+canvas
src/editor/editor.wang   lane EDITOR   editor shell loop, panels, selection, gizm-s free camera
src/editor/scene_io.wang lane EDITOR   scene save/load through `import json;`
src/game/mario.wang      lane GAME     3D platformer: physics, level, camera follow, goals
src/main.wang            integrator    entry: modes `demo|editor|game|bench`
tools/be.wang            lane TOOLING  CLI: run/render/pack/test/status
scripts/*.ps1            lane TOOLING  build/test/render/pack, no CI
```

A lane may **read** any file, may **write** only its own files, and must not create files outside its list.
If a lane needs a new shared symbol, it writes to `docs/lane-notes/<lane>.md` and integrates locally instead.

## 4. Frozen API

### 4.1 `core/bmath.wang`

```wang
pub class Vec2 { x: float64; y: float64; }
pub class Vec3 { x: float64; y: float64; z: float64; }
pub class Vec4 { x: float64; y: float64; z: float64; w: float64; }
pub class Quat { x: float64; y: float64; z: float64; w: float64; }
pub class Mat4 { m: List<float64>; }        // column-major, 16 entries
pub class Rect { x: float64; y: float64; w: float64; h: float64; }

pub fn v2(x: float64, y: float64) -> Vec2
pub fn v3(x: float64, y: float64, z: float64) -> Vec3
pub fn v4(x: float64, y: float64, z: float64, w: float64) -> Vec4
pub fn v3_add(a: Vec3, b: Vec3) -> Vec3
pub fn v3_sub(a: Vec3, b: Vec3) -> Vec3
pub fn v3_scale(a: Vec3, k: float64) -> Vec3
pub fn v3_mul(a: Vec3, b: Vec3) -> Vec3
pub fn v3_dot(a: Vec3, b: Vec3) -> float64
pub fn v3_cross(a: Vec3, b: Vec3) -> Vec3
pub fn v3_len(a: Vec3) -> float64
pub fn v3_norm(a: Vec3) -> Vec3
pub fn v3_lerp(a: Vec3, b: Vec3, t: float64) -> Vec3
pub fn clampf(v: float64, lo: float64, hi: float64) -> float64
pub fn lerpf(a: float64, b: float64, t: float64) -> float64
pub fn rad(deg: float64) -> float64

pub fn mat4_identity() -> Mat4
pub fn mat4_mul(a: Mat4, b: Mat4) -> Mat4
pub fn mat4_translate(t: Vec3) -> Mat4
pub fn mat4_scale(s: Vec3) -> Mat4
pub fn mat4_rotate_x(a: float64) -> Mat4
pub fn mat4_rotate_y(a: float64) -> Mat4
pub fn mat4_rotate_z(a: float64) -> Mat4
pub fn mat4_perspective(fov_rad: float64, aspect: float64, near: float64, far: float64) -> Mat4
pub fn mat4_ortho(l: float64, r: float64, b: float64, t: float64, n: float64, f: float64) -> Mat4
pub fn mat4_look_at(eye: Vec3, target: Vec3, up: Vec3) -> Mat4
pub fn mat4_trs(pos: Vec3, rot_euler: Vec3, scale: Vec3) -> Mat4
pub fn mat4_point(m: Mat4, p: Vec3) -> Vec4      // transform, w kept for perspective divide
pub fn mat4_dir(m: Mat4, p: Vec3) -> Vec3
```

`Mat4.m` is column-major so `mat4_mul(a, b)` matches `a * b` in the usual math sense.

### 4.2 `core/scene.wang`

```wang
pub class Transform { position: Vec3; rotation: Vec3; scale: Vec3; }
pub class Mesh { positions: List<float64>; normals: List<float64>; uvs: List<float64>; indices: List<int64>; }
pub class Material { albedo: int64; emissive: int64; roughness: float64; alpha: int64; texture: Texture; }  // Texture from core/texture.wang
pub class Light { dir: Vec3; color: int64; intensity: float64; casts_shadow: bool; }
pub class Camera { position: Vec3; target: Vec3; up: Vec3; fov_deg: float64; near: float64; far: float64; }
pub class Entity { id: int64; name: string; transform: Transform; mesh: Mesh; material: Material; visible: bool; }
pub class Scene { entities: List<Entity>; light: Light; ambient: float64; }

pub fn transform_default() -> Transform
pub fn camera_default() -> Camera
pub fn light_default() -> Light
pub fn material_default() -> Material
pub fn mesh_cube() -> Mesh
pub fn mesh_plane(subdiv: int64) -> Mesh
pub fn mesh_pyramid() -> Mesh
pub fn entity_new(id: int64, name: string, mesh: Mesh, material: Material) -> Entity
pub fn scene_new() -> Scene
pub fn scene_add(scene: Scene, e: Entity)
pub fn mat_solid(color: int64) -> Material
```

### 4.3 `render/*.wang`

```wang
// raster.wang
pub class Vertex { x: float64; y: float64; z: float64; inv_w: float64; nx: float64; ny: float64; nz: float64; u: float64; v: float64; shade: float64; wx: float64; wy: float64; wz: float64; lx: float64; ly: float64; lz: float64; }
pub class RasterStats { triangles: int64; drawn: int64; culled: int64; clipped: int64; pixels: int64; }
pub fn raster_stats_new() -> RasterStats
pub fn draw_triangle(img: Image, a: Vertex, b: Vertex, c: Vertex, flat: int64, stats: RasterStats) -> void
pub fn draw_triangle_shadow(img: Image, a: Vertex, b: Vertex, c: Vertex, flat: int64, stats: RasterStats, depth: List<float64>, size: int64, light_vp: Mat4, shadow_on: bool, ambient: float64) -> void
// wx/wy/wz = 世界坐标（供阴影用），lx/ly/lz = 光空间 NDC（顶点阶段算一次，片元阶段只插值+查表）。draw_triangle 保留旧签名，内部委托关闭阴影的 draw_triangle_shadow。
pub fn draw_line(img: Image, x0: int64, y0: int64, x1: int64, y1: int64, color: int64) -> void
pub fn project(cam: Camera, vp: Mat4, p: Vec3, w: int64, h: int64) -> Vec4

// shade.wang
pub fn lambert(n: Vec3, light_dir: Vec3, intensity: float64, ambient: float64) -> float64
pub fn diffuse(n: Vec3, light_dir: Vec3, intensity: float64) -> float64   // 只算漫反射；ambient 由片元阶段在阴影相乘之后加
pub fn shade_color(base: int64, k: float64) -> int64

// shadow.wang
pub fn build_light_vp(light: Light) -> Mat4
pub fn shadow_depth_pass(scene: Scene, light: Light, size: int64) -> List<float64>
pub fn shadow_sample(depth: List<float64>, size: int64, nx: float64, ny: float64, lz: float64) -> float64
pub fn shadow_factor(depth: List<float64>, size: int64, light_vp: Mat4, world: Vec3) -> float64
// shadow_sample 返回 PCF lit 分数 [0,1]（2x2 四点平均），不再是 0/1。uv 越界按 lit 处理。
// shadow_factor 签名不变，内部委托 shadow_sample（保留给需要世界坐标的调用方）。

// pipeline.wang
pub class RenderStats { triangles: int64; drawn: int64; culled: int64; pixels: int64; shadow_texels: int64; ms_setup: int64; ms_raster: int64; }
pub fn render_stats_new() -> RenderStats
pub fn render_scene(scene: Scene, cam: Camera, img: Image, stats: RenderStats) -> void

// backend.wang
pub fn backend_names() -> List<string>          // ["soft","vulkan","metal","webgpu"]
pub fn backend_status(name: string) -> string   // "implemented" | "blocked: <reason>"
pub fn backend_select(name: string) -> string   // "" on success, error text otherwise. Must never silently downgrade.

// graphics/vulkan.wang
pub class ProbeInfo { available: bool; device_name: string; api_version: int64; vram_mb: float64; reason: string; }
pub fn probe() -> ProbeInfo                     // real runtime probe: LoadLibraryW("vulkan-1.dll") + vkGetInstanceProcAddr
pub fn spv_fingerprint(name: string) -> ProbeInfo
pub fn validate_spv(hex: string, expected_len: int64, expected_hash: string) -> string
// linked() 契约变更：由固定 false 改为运行期真探测（auto vk = vulkan.linked(); if (vk)）
```

### 4.4 `ui/*.wang`

```wang
// text.wang
pub fn glyph_rows(ch: string) -> List<int64>    // 7 rows, 5 bits each, ASCII 32..126, 0 otherwise
pub fn text_width(size: int64, s: string) -> int64
pub fn draw_text(img: Image, x: int64, y: int64, size: int64, color: int64, s: string) -> void

// atlas.wang
pub class AtlasEntry { id: int64; x: int64; y: int64; w: int64; h: int64; }
pub class Atlas { size: int64; entries: List<AtlasEntry>; cursor_x: int64; cursor_y: int64; row_h: int64; }
pub fn atlas_new(size: int64) -> Atlas
pub fn atlas_add(atlas: Atlas, id: int64, w: int64, h: int64) -> AtlasEntry
pub fn atlas_find(atlas: Atlas, id: int64) -> AtlasEntry

// batch.wang
pub class UiVertex { x: float64; y: float64; u: float64; v: float64; color: int64; }
pub class DrawBatch { atlas_id: int64; start: int64; count: int64; }
pub class BatchBuilder { verts: List<UiVertex>; batches: List<DrawBatch>; dirty: bool; rebuilds: int64; }
pub fn batch_new() -> BatchBuilder
pub fn batch_begin(b: BatchBuilder)                     // marks dirty, clears
pub fn batch_quad(b: BatchBuilder, x: float64, y: float64, w: float64, h: float64, color: int64, atlas_id: int64)
pub fn batch_flush(b: BatchBuilder, img: Image) -> int64  // returns draw calls issued; merges by atlas_id + color run
pub fn batch_stats(b: BatchBuilder) -> string

// event.wang
pub class Pointer { x: int64; y: int64; down: bool; pressed: bool; released: bool; }
pub class UiEvent { target_id: int64; kind: string; }   // kind: hover|press|release|click|drag
pub fn hit_rect(px: int64, py: int64, x: float64, y: float64, w: float64, h: float64) -> bool
pub fn dispatch(pointer: Pointer, ids: List<int64>, rects: List<Rect>) -> UiEvent

// canvas.wang
pub class RectTransform { anchor_min: Vec2; anchor_max: Vec2; offset_min: Vec2; offset_max: Vec2; pivot: Vec2; }
pub class Canvas { w: int64; h: int64; scale: float64; }
pub fn rt_fill() -> RectTransform                        // stretch anchors
pub fn rt_anchored(min: Vec2, max: Vec2, off_min: Vec2, off_max: Vec2) -> RectTransform
pub fn rt_solve(canvas: Canvas, parent: Rect, rt: RectTransform) -> Rect

// widgets.wang
pub class Widget { id: int64; kind: string; rect: Rect; color: int64; text: string; visible: bool; }
pub fn widget_new(id: int64, kind: string, rect: Rect, color: int64, text: string) -> Widget
pub fn widget_image(id: int64, rect: Rect, color: int64) -> Widget
pub fn widget_button(id: int64, rect: Rect, color: int64, text: string) -> Widget
pub fn widget_text(id: int64, rect: Rect, color: int64, text: string) -> Widget
pub fn widgets_draw(b: BatchBuilder, img: Image, ws: List<Widget>, pointer: Pointer) -> int64

// virtual_list.wang（native 虚拟化列表；行复用池 + 可见区裁剪 + 索引访问器）
pub interface VirtualSource { fn count() -> int64; fn label(i: int64) -> string; fn row_height(i: int64) -> float64; }
pub class VirtualRow { index: int64; rect: Rect; label: string; color: int64; }
pub class VirtualList { view: Rect; source: VirtualSource; variable: bool; fixed_h: float64; spacing: float64; estimate_h: float64; scroll: float64; velocity: float64; pool: List<VirtualRow>; first: int64; last: int64; cache: List<float64>; first_top: float64; refilled: int64; }
pub fn vl_new(view: Rect, source: VirtualSource, variable: bool, fixed_h: float64, spacing: float64, estimate_h: float64) -> VirtualList
pub fn vl_pool_size(vl: VirtualList) -> int64                 // 池内 ever-allocated 控件数（回收不缩容）
pub fn vl_bound_count(vl: VirtualList) -> int64               // 当前绑定到可见行的槽位数
pub fn vl_first(vl: VirtualList) -> int64
pub fn vl_last(vl: VirtualList) -> int64
pub fn vl_total_height(vl: VirtualList) -> float64
pub fn vl_max_offset(vl: VirtualList) -> float64
pub fn vl_scrollbar_visible(vl: VirtualList) -> bool
pub fn vl_row_rect(vl: VirtualList, index: int64) -> Rect
pub fn vl_retained_bytes(vl: VirtualList) -> int64            // 引擎侧记账留存字节（非宿主 RSS）
pub fn vl_retained_mb(vl: VirtualList) -> float64
pub fn vl_scroll_to_index(vl: VirtualList, i: int64, align: string)  // align: top|center|bottom
pub fn vl_set_velocity(vl: VirtualList, v: float64)
pub fn vl_step(vl: VirtualList)                               // 一帧：速度推进 + 惯性衰减 + 边界吸附 + 复用池对账
pub fn vl_draw(vl: VirtualList, b: BatchBuilder)               // 只喂批次，不 flush；与其余 UI 同批
```

### 4.5 `camera/virtual_camera.wang`

Cinemachine-style virtual cameras. Deterministic: `vcam_tick(v, dt)` reads no wall clock and no random source.

```wang
pub class Shot { position: Vec3; look: Vec3; up: Vec3; fov: float64; near: float64; far: float64; ortho: bool; ortho_size: float64; }
pub class Damp1 { value: float64; velocity: float64; }
pub class VirtualCamera { id: int64; name: string; active: bool; priority: int64; follow: Vec3; look_at: Vec3; has_follow: bool; has_look: bool; offset: Vec3; aim_offset: Vec3; pos: Vec3; look: Vec3; vel_pos: Vec3; vel_look: Vec3; damping: Vec3; dead_w: float64; dead_h: float64; fov: float64; near: float64; far: float64; ortho: bool; ortho_size: float64; impulse: Vec3; impulse_decay: float64; }
pub class CameraBrain { vcams: List<VirtualCamera>; active_id: int64; out: Shot; prev: Shot; has_out: bool; has_prev: bool; blend_time: float64; blend_elapsed: float64; blend_style: string; switches: int64; }

pub fn smooth_damp(current: float64, target: float64, velocity: float64, smooth_time: float64, dt: float64) -> Damp1
pub fn vcam_new(id: int64, name: string) -> VirtualCamera
pub fn vcam_set_follow(v: VirtualCamera, p: Vec3)
pub fn vcam_set_look_at(v: VirtualCamera, p: Vec3)
pub fn vcam_set_offset(v: VirtualCamera, p: Vec3)
pub fn vcam_set_aim_offset(v: VirtualCamera, p: Vec3)
pub fn vcam_set_damping(v: VirtualCamera, x: float64, y: float64, z: float64)
pub fn vcam_set_dead_zone(v: VirtualCamera, w: float64, h: float64)
pub fn vcam_set_priority(v: VirtualCamera, p: int64)
pub fn vcam_set_active(v: VirtualCamera, on: bool)
pub fn vcam_snap(v: VirtualCamera)                              // jump to targets, clear spring velocity
pub fn vcam_add_impulse(v: VirtualCamera, x: float64, y: float64, z: float64)
pub fn vcam_tick(v: VirtualCamera, dt: float64)                 // deterministic; no allocation
pub fn vcam_shot(v: VirtualCamera) -> Shot
pub fn shot_lerp(a: Shot, b: Shot, t: float64) -> Shot
pub fn shot_to_camera(s: Shot) -> scene.Camera                 // bridge to the software renderer
pub fn brain_new() -> CameraBrain
pub fn brain_add(b: CameraBrain, v: VirtualCamera)
pub fn brain_find(b: CameraBrain, id: int64) -> int64           // -1 when missing
pub fn brain_get(b: CameraBrain, id: int64) -> VirtualCamera    // sentinel id=-1 when missing
pub fn brain_set_active(b: CameraBrain, id: int64)
pub fn brain_tick(b: CameraBrain, dt: float64) -> Shot          // select -> tick -> blend
pub fn brain_blending(b: CameraBrain) -> bool
pub fn brain_stats(b: CameraBrain) -> string
```

### 4.6 `editor/scene_io_yaml.wang`

```wang
pub fn doc_to_yaml(d: Doc) -> string      // Doc from editor/scene_io.wang
pub fn doc_from_yaml(text: string) -> Doc
pub fn yaml_save(d: Doc, path: string) -> int64
pub fn yaml_load(path: string) -> Doc
```

Pure Wang writer **and** subset reader; the builtin `Yaml.Parse` is deliberately not used (its AOT runtime is a minimal flat parser, the interpreter's is full serde_yaml). Interpreter and native AOT therefore produce identical results. `editor/scene_io.wang` exports `mesh_kind_of` for this module.

### 4.7 `core/component.wang` + `camera/camera_component.wang`

```wang
// core/component.wang
pub interface Component {
    fn kind() -> string; fn entity() -> int64; fn enabled() -> bool; fn set_enabled(on: bool);
    fn tick(dt: float64);
    fn prop_count() -> int64; fn prop_name(i: int64) -> string;
    fn prop_f64(i: int64) -> float64; fn set_prop_f64(i: int64, value: float64) -> bool;
    fn to_data() -> string;
}
pub class NullComponent implements Component { id: int64; }
pub class ComponentRegistry { items: List<Component>; attached: int64; detached: int64; replaced: int64; ticks: int64; }
pub fn reg_new() -> ComponentRegistry
pub fn reg_attach(r: ComponentRegistry, c: Component) -> int64      // replace-in-place on same (entity, kind)
pub fn reg_detach(r: ComponentRegistry, entity: int64, kind: string) -> bool
pub fn reg_find(r: ComponentRegistry, entity: int64, kind: string) -> int64   // -1 when absent
pub fn reg_has(r: ComponentRegistry, entity: int64, kind: string) -> bool
pub fn reg_get(r: ComponentRegistry, entity: int64, kind: string) -> Component // NullComponent when absent
pub fn reg_at(r: ComponentRegistry, i: int64) -> Component
pub fn reg_count(r: ComponentRegistry, entity: int64) -> int64
pub fn reg_count_kind(r: ComponentRegistry, kind: string) -> int64
pub fn reg_entities(r: ComponentRegistry) -> List<int64>
pub fn reg_kinds(r: ComponentRegistry, entity: int64) -> List<string>
pub fn reg_tick(r: ComponentRegistry, dt: float64)
pub fn reg_snapshot(r: ComponentRegistry) -> List<string>          // hot-reload portable text
pub fn reg_clear(r: ComponentRegistry)
pub fn reg_stats(r: ComponentRegistry) -> string
pub fn fmt6(v: float64) -> string
pub fn i_text(v: int64) -> string

// camera/camera_component.wang
pub class CameraComponent implements Component { ent: int64; on: bool; cam: VirtualCamera; }
pub fn camera_component_new(entity: int64, cam: VirtualCamera) -> CameraComponent
pub fn camera_attach(r: ComponentRegistry, entity: int64, cam: VirtualCamera) -> int64
pub fn camera_component_restore(line: string) -> CameraComponent
```

CameraComponent props: 0-2 `follow_x/y/z` (writable), 3 `fov` (writable), 4 `priority` (writable), 5-7 `x/y/z` resolved position (read-only).

### 4.8 `scene/prefab.wang`

```wang
pub class PrefabEntity { local_id: int64; name: string; mesh: Mesh; visible: bool; position: Vec3; rotation: Vec3; scale: Vec3; albedo: int64; asset: string; }
pub class NestedPrefab { local_id: int64; child: Prefab; offset: Vec3; }
pub class Prefab { name: string; entities: List<PrefabEntity>; children: List<NestedPrefab>; }
pub class InstanceEntity { local_id: int64; live_id: int64; asset_handle: int64; asset_path: string; }
pub class Override { local_id: int64; field: string; x: float64; y: float64; z: float64; v: int64; }
pub class PrefabInstance { prefab_name: string; entries: List<InstanceEntity>; overrides: List<Override>; next_id: int64; }
pub class PrefabDiff { added: int64; modified: int64; removed: int64; assets_swapped: int64; }

pub fn prefab_new(name: string) -> Prefab
pub fn prefab_from_scene(sc: Scene, name: string) -> Prefab          // local_id = entity id
pub fn prefab_add(p: Prefab, local_id: int64, name: string, mesh: Mesh, pos: Vec3, albedo: int64) -> PrefabEntity
pub fn prefab_add_nested(p: Prefab, local_id: int64, child: Prefab, offset: Vec3)
pub fn prefab_flatten(p: Prefab) -> Prefab          // nested -> flat keys; top-level ids unchanged
pub fn prefab_find(p: Prefab, local_id: int64) -> int64              // -1 when absent
pub fn prefab_set_asset(p: Prefab, local_id: int64, path: string) -> bool
pub fn prefab_asset(p: Prefab, local_id: int64) -> string
pub fn prefab_next_id(sc: Scene) -> int64
pub fn instance_find(inst: PrefabInstance, local_id: int64) -> int64
pub fn scene_find(sc: Scene, id: int64) -> int64
pub fn diff_new() -> PrefabDiff
pub fn diff_add(acc: PrefabDiff, d: PrefabDiff)
pub fn prefab_instantiate(p: Prefab, sc: Scene, mgr: AssetManager, first_id: int64) -> PrefabInstance
pub fn prefab_apply(p: Prefab, inst: PrefabInstance, sc: Scene, mgr: AssetManager) -> PrefabDiff
pub fn prefab_apply_all(p: Prefab, insts: List<PrefabInstance>, sc: Scene, mgr: AssetManager) -> PrefabDiff
pub fn instance_override_count(inst: PrefabInstance) -> int64
pub fn instance_set_vec(inst: PrefabInstance, local_id: int64, field: string, v: Vec3) -> bool   // field: position|rotation|scale
pub fn instance_set_int(inst: PrefabInstance, local_id: int64, field: string, value: int64) -> bool // field: albedo|visible
pub fn instance_clear_override(inst: PrefabInstance, local_id: int64, field: string) -> bool
```

Asset rule: a non-empty template `asset` path is authoritative (changed path releases the old handle and loads the new one); an empty path means unmanaged, so the instance keeps its current asset.

### 4.9 `core/texture_bc.wang` + `assets/texture.wang`

```wang
// core/texture_bc.wang - BC1 (DXT1)
pub fn rgb565(r8: int64, g8: int64, b8: int64) -> int64
pub fn rgb565_r(c: int64) -> int64
pub fn rgb565_g(c: int64) -> int64
pub fn rgb565_b(c: int64) -> int64
pub fn block_palette(c0: int64, c1: int64) -> List<int64>
pub fn encode_block(px: List<int64>) -> List<int64>        // 16 packed RGB -> 8 bytes
pub fn decode_block(bytes: List<int64>) -> List<int64>     // 8 bytes -> 16 packed RGB
pub fn block_mae(a: List<int64>, b: List<int64>) -> float64
pub fn encode_image(img: Image) -> List<int64>
pub fn decode_image(bytes: List<int64>, w: int64, h: int64) -> Image
pub fn image_mae(a: Image, b: Image) -> float64
pub fn bc1_size(w: int64, h: int64) -> int64
pub fn raw_size(w: int64, h: int64) -> int64
pub fn compression_ratio(w: int64, h: int64) -> float64

// assets/texture.wang
pub class TextureAsset { path: string; w: int64; h: int64; format: string; handle: int64; data: List<int64>; }
pub class TextureStore { mgr: AssetManager; textures: List<TextureAsset>; }
pub fn store_new() -> TextureStore
pub fn tex_load(st: TextureStore, img: Image, path: string) -> int64   // cached by path
pub fn tex_count(st: TextureStore) -> int64
pub fn tex_path(st: TextureStore, i: int64) -> string
pub fn tex_format(st: TextureStore, i: int64) -> string
pub fn tex_refs(st: TextureStore, i: int64) -> int64
pub fn tex_bytes(st: TextureStore, i: int64) -> int64
pub fn tex_ratio(st: TextureStore, i: int64) -> float64
pub fn tex_disk_reads(st: TextureStore) -> int64
pub fn tex_decode(st: TextureStore, i: int64) -> Image
pub fn tex_release(st: TextureStore, i: int64)
pub fn tex_swap(st: TextureStore, i: int64, img: Image) -> int64     // keeps path/handle/refcount
```

// core/texture.wang - sampled BC1 texture
```wang
pub class Texture { w: int64; h: int64; data: List<int64>; }
pub fn texture_none() -> Texture
pub fn texture_from_bc1(w: int64, h: int64, data: List<int64>) -> Texture
pub fn texture_is_empty(t: Texture) -> bool
pub fn texture_sample(t: Texture, u: float64, v: float64) -> int64   // nearest, repeat wrap, packed RGB

// render/raster.wang - textured entry added (draw_triangle_shadow unchanged)
pub fn draw_triangle_textured(img: Image, a: Vertex, b: Vertex, c: Vertex, flat: int64, stats: RasterStats, depth: List<float64>, size: int64, light_vp: Mat4, shadow_on: bool, ambient: float64, tex: Texture) -> void

// graphics/vulkan.wang
pub fn draw_texture_probe_fmt(width: int64, height: int64, tx_bits: int64, tex_format: int64, tex_data: List<int64>) -> UboProbe
```

// core/texture_bc7.wang - BC7 mode 6
pub class BitWriter { bits: List<int64>; }
pub class BitReader { bits: List<int64>; pos: int64; }
pub fn bw_new() -> BitWriter
pub fn bw_put(w: BitWriter, value: int64, count: int64)
pub fn bw_bytes(w: BitWriter) -> List<int64>
pub fn br_new(bytes: List<int64>) -> BitReader
pub fn br_get(r: BitReader, count: int64) -> int64
pub fn bc7_encode_block(px: List<int64>) -> List<int64>   // 16 packed RGB -> 16 bytes
pub fn bc7_decode_block(bytes: List<int64>) -> List<int64>
pub fn bc7_is_mode6(bytes: List<int64>) -> bool
pub fn bc7_size(w: int64, h: int64) -> int64
pub fn bc7_encode_image(img: Image) -> List<int64>
pub fn bc7_decode_image(bytes: List<int64>, w: int64, h: int64) -> Image
pub fn bc7_image_mae(a: Image, b: Image) -> float64

// core/texture_etc2.wang
pub fn etc2_mode(bytes: List<int64>) -> string        // individual|differential|t|h|planar
pub fn etc2_block_valid(bytes: List<int64>) -> bool
pub fn etc2_decode_block(bytes: List<int64>) -> List<int64>
pub fn etc2_size(w: int64, h: int64) -> int64
pub fn etc2_decode_image(bytes: List<int64>, w: int64, h: int64) -> Image
pub fn etc2_encode_block(px: List<int64>) -> List<int64>
pub fn etc2_encode_image(img: Image) -> List<int64>
pub fn etc2_image_mae(a: Image, b: Image) -> float64

// core/texture.wang
pub fn texture_from_etc2(w: int64, h: int64, data: List<int64>) -> Texture

// core/texture_astc.wang (void-extent slice)
pub fn astc_block_bytes() -> int64
pub fn astc_size(w: int64, h: int64) -> int64
pub fn astc_is_void_extent(bytes: List<int64>) -> bool
pub fn astc_decode_block(bytes: List<int64>) -> List<int64>          // packed RGB
pub fn astc_decode_block_rgba(bytes: List<int64>) -> List<int64>     // packed r<<24|g<<16|b<<8|a
pub fn astc_decode_block_hdr16(bytes: List<int64>) -> List<int64>    // 64 FP16 bit patterns (16 texels x RGBA)
pub fn astc_decode_block_hdr(bytes: List<int64>) -> List<float64>    // 64 float64; non-finite halves map to 0.0
pub fn astc_void_extent_encode(r: int64, g: int64, b: int64, a: int64) -> List<int64>
pub fn astc_encode_image(img: Image) -> List<int64>
pub fn astc_decode_image(bytes: List<int64>, w: int64, h: int64) -> Image
pub fn astc_encode_block(px: List<int64>) -> List<int64>        // 16 packed RGB -> 16 bytes
pub fn astc_encode_image(img: Image) -> List<int64>
pub fn astc_infill_weights(wx: int64, wy: int64, plane: List<int64>) -> List<int64>   // weight grid -> 4x4 texel weights

// core/texture.wang
pub fn texture_from_astc(w: int64, h: int64, data: List<int64>) -> Texture        // 16-byte blocks

// ASTC header parsing (foundation for weight-grid modes)
pub class AstcHeader { valid: bool; is_constant: bool; weight_x: int64; weight_y: int64; dual_plane: bool; }
pub fn astc_header(bytes: List<int64>) -> AstcHeader
pub fn astc_ise_bitcount(count: int64, q: int64) -> int64
pub fn astc_ise_decode(bytes: List<int64>, bit_offset: int64, count: int64, q: int64) -> List<int64>
pub fn astc_weight_value(q: int64, index: int64) -> int64
pub class AstcWeights { valid: bool; weight_x: int64; weight_y: int64; dual_plane: bool; quant_mode: int64; plane1: List<int64>; plane2: List<int64>; }
pub fn astc_decode_weights(bytes: List<int64>) -> AstcWeights   // weight-grid order, 0..64, before infill

// core/texture_astc_weights.wang
pub fn weight_levels(q: int64) -> int64              // 2,3,4,5,6,8,10,12,16,20,24,32
pub fn weight_unquant(q: int64, v: int64) -> int64   // 0..64, exact ASTC table
```

### 4.10 `tools/mcp_registry.wang` + `editor/editor_mcp.wang`

```wang
pub interface ToolExecutor { fn execute(name: string, args: json) -> json; }
pub interface ResourceReader { fn read(uri: string) -> string; }
pub class NullResourceReader implements ResourceReader { }
pub class ToolDef { name: string; title: string; description: string; input_schema: json; }
pub class ResourceDef { uri: string; name: string; description: string; mime_type: string; }
pub class ToolRegistry { tools: List<ToolDef>; resources: List<ResourceDef>; calls: int64; rejected: int64; }
pub fn registry_new() -> ToolRegistry
pub fn tool_register(r: ToolRegistry, name: string, title: string, description: string, schema: json) -> bool
pub fn tool_unregister(r: ToolRegistry, name: string) -> bool
pub fn tool_find(r: ToolRegistry, name: string) -> int64
pub fn tool_count(r: ToolRegistry) -> int64
pub fn tool_names(r: ToolRegistry) -> List<string>
pub fn prop_int(desc: string) -> json                     // also prop_num / prop_str / prop_bool
pub fn schema_object(props: json, required: json) -> json
pub fn schema_empty() -> json
pub fn tool_ok() -> json
pub fn tool_error(message: string) -> json
pub fn rpc_result(id: json, result: json) -> json
pub fn rpc_error(id: json, code: int64, message: string) -> json
pub fn mcp_initialize(r: ToolRegistry, id: json) -> json
pub fn mcp_tools_list(r: ToolRegistry, id: json) -> json
pub fn mcp_handle(r: ToolRegistry, req: json, exec: ToolExecutor) -> json   // NullResourceReader
pub fn mcp_handle_with(r: ToolRegistry, req: json, exec: ToolExecutor, reader: ResourceReader) -> json
pub fn mcp_resources_read(r: ToolRegistry, id: json, uri: string, reader: ResourceReader) -> json
pub fn registry_stats(r: ToolRegistry) -> string
pub fn resource_register(r: ToolRegistry, uri: string, name: string, description: string, mime: string) -> bool
pub fn resource_find(r: ToolRegistry, uri: string) -> int64
pub fn resource_count(r: ToolRegistry) -> int64
pub fn mcp_resources_list(r: ToolRegistry, id: json) -> json

// tools/mcp_transport.wang - NDJSON framing (transport-agnostic session)
pub class McpSession { registry: ToolRegistry; executor: ToolExecutor; reader: ResourceReader; served: int64; notifications: int64; }
pub fn session_new(registry: ToolRegistry, executor: ToolExecutor) -> McpSession
pub fn session_new_with_reader(registry: ToolRegistry, executor: ToolExecutor, reader: ResourceReader) -> McpSession
pub fn session_handle(s: McpSession, line: string) -> string        // one request line -> one response line ("" for notifications)
pub fn session_serve_all(s: McpSession, input: string) -> string     // whole NDJSON script -> NDJSON responses

// editor/editor_mcp.wang
pub class EditorExecutor implements ToolExecutor { st: EditorState; }
pub fn editor_mcp_tools() -> ToolRegistry
pub fn editor_executor(st: EditorState) -> EditorExecutor
```

Handled methods: `initialize`, `ping`, `tools/list`, `tools/call`, `resources/list`, `resources/read`. Error codes: -32600 invalid request, -32601 method not found, -32602 invalid params / unknown tool.
### 4.11 `render/post.wang`

```wang
pub class PostSettings { bloom_threshold: int64; bloom_strength: float64; bloom_radius: int64; tonemap: bool; vignette: float64; saturation: float64; gamma: float64; }
pub fn post_default() -> PostSettings
pub fn tonemap(img: Image)
pub fn brightness_contrast(img: Image, brightness: int64, contrast: float64)
pub fn saturate(img: Image, amount: float64)
pub fn vignette(img: Image, strength: float64)
pub fn gamma(img: Image, g: float64)
pub fn bloom(img: Image, scratch: Image, threshold: int64, radius: int64, strength: float64)
pub fn box_blur(img: Image, radius: int64)
pub fn post_apply(img: Image, scratch: Image, s: PostSettings)   // bloom -> tonemap -> vignette -> saturation -> gamma
```

### 4.12 `scene/obj_loader.wang`

```wang
pub fn obj_load_text(text: string) -> scene.Mesh
pub fn obj_load(path: string) -> scene.Mesh

// scene/gltf_loader.wang
pub fn hex_to_bytes(hex: string) -> List<int64>
pub fn f32_at(bytes: List<int64>, off: int64) -> float64
pub fn u16_at(bytes: List<int64>, off: int64) -> int64
pub fn u32_at(bytes: List<int64>, off: int64) -> int64
pub fn gltf_load(json_text: string, bin_hex: string) -> scene.Mesh   // first mesh, first primitive
```

`v/vn/vt`, `f` with `v`, `v/vt`, `v//vn`, `v/vt/vn`, negative indices, polygon fan triangulation, merged objects, `(v,vt,vn)` vertex dedup.

### 4.13 `game/tilemap.wang`

```wang
pub class Tileset { tile_w: int64; tile_h: int64; colors: List<int64>; }
pub class TilemapLayer { name: string; w: int64; h: int64; cells: List<int64>; origin_x: float64; origin_y: float64; visible: bool; }
pub class Tilemap { tileset: Tileset; layers: List<TilemapLayer>; }
pub fn tileset_new(tile_w: int64, tile_h: int64) -> Tileset
pub fn tileset_add(ts: Tileset, color: int64) -> int64
pub fn tileset_color(ts: Tileset, id: int64) -> int64
pub fn layer_new(name: string, w: int64, h: int64) -> TilemapLayer
pub fn tilemap_new(ts: Tileset) -> Tilemap
pub fn tilemap_add_layer(tm: Tilemap, layer: TilemapLayer) -> int64
pub fn layer_in_bounds(layer: TilemapLayer, x: int64, y: int64) -> bool
pub fn layer_set(layer: TilemapLayer, x: int64, y: int64, id: int64) -> bool
pub fn layer_get(layer: TilemapLayer, x: int64, y: int64) -> int64
pub fn layer_fill(layer: TilemapLayer, id: int64)
pub fn world_to_cell_x(layer: TilemapLayer, ts: Tileset, wx: float64) -> int64
pub fn world_to_cell_y(layer: TilemapLayer, ts: Tileset, wy: float64) -> int64
pub fn tilemap_draw_view(tm: Tilemap, b: BatchBuilder, view: Rect) -> int64
```

### 4.14 `graphics/gpu_scene.wang`

```wang
pub class SceneFrame { ... }      // ok, gpu_px, sw_px, overlap, union, color_match, post_diff, hashes
pub fn scene_frame(sc: scene.Scene, cam: scene.Camera, w: int64, h: int64) -> SceneFrame
```

GPU scene pass (vertex buffer + UBO viewProj + albedo palette texture) and a full-screen tonemap pass, with a software raster / CPU post baseline for comparison. Depth attachment is `[blocked]` on this machine.

### 4.15 GPU depth / post / UI probes

```wang
// graphics/gpu_depth.wang
pub class DepthFrame { ok: bool; error: string; device_result: int64; rp_result: int64; pipe_result: int64; submit_result: int64; wait_result: int64; width: int64; height: int64; clear_a: int64; far_a: int64; near_a: int64; other_a: int64; clear_b: int64; far_b: int64; near_b: int64; other_b: int64; diff_pixels: int64; depth_clear: int64; }
pub fn depth_probe(width: int64, height: int64) -> DepthFrame

// graphics/gpu_post.wang
pub class PostFrame { ok: bool; error: string; submit_result: int64; wait_result: int64; width: int64; height: int64; gpu_nonblack: int64; cpu_nonblack: int64; avg_diff: float64; max_diff: int64; gpu_img: Image; cpu_img: Image; }
pub fn post_probe(width: int64, height: int64) -> PostFrame

// graphics/gpu_ui.wang
pub class UiFrame { ok: bool; error: string; submit_result: int64; wait_result: int64; width: int64; height: int64; quads: int64; batches: int64; gpu_pixels: int64; sw_pixels: int64; match_pixels: int64; mismatch_pixels: int64; gpu_img: Image; sw_img: Image; }
pub fn ui_probe(width: int64, height: int64) -> UiFrame
```

### 4.16 `tools/asmdef.wang`

```wang
pub class AsmDef { name: string; root: string; references: List<string>; optional_refs: List<string>; define_constraints: List<string>; platforms: List<string>; exclude_platforms: List<string>; allow_unsafe: bool; test_assembly: bool; }
pub class AsmGraph { defs: List<AsmDef>; }
pub class ResolveResult { ok: bool; errors: List<string>; }
pub class ValidateResult { ok: bool; errors: List<string>; }
pub class PruneResult { retained: List<string>; excluded: List<string>; disabled_hits: List<string>; }
pub class AsmStats { total: int64; retained: int64; excluded: int64; disabled: int64; }
pub fn int_text(v: int64) -> string
pub fn def_new(name: string, root: string) -> AsmDef
pub fn def_eq(a: AsmDef, b: AsmDef) -> bool
pub fn def_add_ref(d: AsmDef, name: string)
pub fn def_add_optional_ref(d: AsmDef, name: string)
pub fn def_add_constraint(d: AsmDef, expr: string)
pub fn parse_asmdef(text: string) -> AsmDef
pub fn serialize_asmdef(d: AsmDef) -> string
pub fn graph_new() -> AsmGraph
pub fn find(g: AsmGraph, name: string) -> int64          // -1 when absent
pub fn register(g: AsmGraph, d: AsmDef) -> string        // "" ok
pub fn register_text(g: AsmGraph, text: string) -> string
pub fn def_count(g: AsmGraph) -> int64
pub fn def_at(g: AsmGraph, i: int64) -> AsmDef
pub fn def_names(g: AsmGraph) -> List<string>
pub fn resolve(g: AsmGraph) -> ResolveResult
pub fn platform_matches(d: AsmDef, platform: string) -> bool
pub fn constraints_satisfied(d: AsmDef, defines: List<string>) -> bool
pub fn validate(g: AsmGraph, platform: string, defines: List<string>) -> ValidateResult
pub fn prune(g: AsmGraph, entries: List<string>, disabled: List<string>) -> PruneResult
pub fn prune_stats(g: AsmGraph, res: PruneResult) -> AsmStats
pub fn stats_text(s: AsmStats) -> string
pub fn prune_summary(g: AsmGraph, res: PruneResult) -> string
```

### 4.17 `graphics/gpu_shadow.wang`

```wang

```

### 4.18 `render/engine_frame.wang`

```wang
pub class EngineFrame { ok: bool; error: string; width: int64; height: int64; scene_ok: bool; depth_ok: bool; shadow_ok: bool; post_ok: bool; ui_ok: bool; gpu_pixels: int64; sw_pixels: int64; color_match: int64; depth_diff_pixels: int64; shadow_lit: int64; shadow_occluded: int64; shadow_max_diff: int64; ui_quads: int64; ui_mismatch: int64; final_nonblack: int64; final_hash: int64; final_img: Image; }
pub fn engine_frame(sc: Scene, cam: Camera, w: int64, h: int64, out_path: string) -> EngineFrame
pub fn describe(f: EngineFrame) -> string
```

### 4.19 `render/camera_stack.wang`

```wang
pub class StackEntry { id: int64; name: string; priority: int64; enabled: bool; viewport: Rect; clear: string; clear_color: int64; order: int64; source: Image; has_target: bool; target: Image; scale: bool; shot: Shot; has_shot: bool; }
pub class CameraStack { name: string; entries: List<StackEntry>; }
pub class StackScratch { order: List<int64>; }
pub class PixelRect { x: int64; y: int64; w: int64; h: int64; }
pub class ResolveStats { ok: bool; error: string; total: int64; enabled: int64; drawn: int64; skipped: int64; screen: int64; offscreen: int64; clear_pixels: int64; blit_pixels: int64; frame_hash: int64; order_text: string; }
pub fn stack_new(name: string) -> CameraStack
pub fn stack_scratch_new() -> StackScratch
pub fn viewport_full() -> Rect
pub fn viewport_quad(x: float64, y: float64, w: float64, h: float64) -> Rect
pub fn entry_new(id: int64, name: string, priority: int64, source: Image, vp: Rect, clear: string, clear_color: int64) -> StackEntry
pub fn entry_set_target(e: StackEntry, target: Image)
pub fn entry_clear_target(e: StackEntry)
pub fn entry_from_vcam(v: VirtualCamera, source: Image, vp: Rect, clear: string, clear_color: int64) -> StackEntry
pub fn entry_camera(e: StackEntry) -> Camera
pub fn stack_add(s: CameraStack, e: StackEntry) -> string
pub fn viewport_pixels(r: Rect, w: int64, h: int64) -> PixelRect
pub fn stack_validate(s: CameraStack) -> string
pub fn stack_resolve(scratch: StackScratch, s: CameraStack, main: Image) -> ResolveStats
pub fn stack_describe(st: ResolveStats) -> string
```

### 4.20 `render/post_volume.wang`

```wang
pub class VolumeParams { brightness: int64; contrast: int64; saturation: int64; vignette_strength: int64; vignette_radius: int64; bloom_threshold: int64; bloom_strength: int64; tonemap: bool; }
pub class VolumeScratch { bright: Image; tmp: Image; }
pub class VolumeStats { ok: bool; error: string; width: int64; height: int64; pixels: int64; nonblack: int64; bright_px: int64; frame_hash: int64; }
pub class CompareStats { pixels: int64; diff_pixels: int64; avg_diff: float64; max_diff: int64; }
pub fn volume_default() -> VolumeParams
pub fn volume_scratch_new(w: int64, h: int64) -> VolumeScratch
pub fn volume_copy(dst: Image, src: Image)
pub fn volume_validate(p: VolumeParams) -> string
pub fn volume_render(src: Image, scratch: VolumeScratch, dst: Image, p: VolumeParams) -> VolumeStats
pub fn volume_to_post(p: VolumeParams) -> PostSettings
pub fn volume_compare(a: Image, b: Image) -> CompareStats
pub fn volume_describe(st: VolumeStats) -> string
```

### 4.21 `runtime/hot_reload.wang`

```wang
pub class Sprite { local_id: int64; name: string; x: int64; y: int64; w: int64; h: int64; color: int64; asset: string; visible: bool; }
pub class Prefab { name: string; sprites: List<Sprite>; }
pub class Instance { prefab_name: string; sprites: List<Sprite>; }
pub class AssetEntry { name: string; img: Image; }
pub class StoreSnapshot { version: int64; label: string; prefabs: List<Prefab>; instances: List<Instance>; assets: List<AssetEntry>; }
pub class HotReloadStore { prefabs: List<Prefab>; instances: List<Instance>; assets: List<AssetEntry>; snapshots: List<StoreSnapshot>; version: int64; changes: int64; last_op: string; last_error: string; }
pub class ChangeResult { ok: bool; count: int64; version: int64; error: string; }
pub class RollbackResult { ok: bool; restored_version: int64; restored_label: string; count: int64; error: string; }
pub class RenderStats { pixels: int64; coverage_sum: int64; ops: int64; sprites: int64; }
pub class FrameProof { pixels: int64; coverage: int64; ops: int64; hash: int64; }
pub class ScenarioReport { base: FrameProof; added: FrameProof; edited: FrameProof; swapped: FrameProof; rolled: FrameProof; reg: ChangeResult; ovr: ChangeResult; swp: ChangeResult; rb: RollbackResult; deterministic: bool; }
pub fn store_new() -> HotReloadStore
pub fn prefab_new(name: string) -> Prefab
pub fn prefab_add_solid(p: Prefab, local_id: int64, name: string, x: int64, y: int64, w: int64, h: int64, color: int64)
pub fn prefab_add_textured(p: Prefab, local_id: int64, name: string, x: int64, y: int64, asset: string)
pub fn put_asset(store: HotReloadStore, name: string, img: Image) -> ChangeResult
pub fn register_prefab(store: HotReloadStore, def: Prefab) -> ChangeResult
pub fn apply_override(store: HotReloadStore, inst_index: int64, local_id: int64, field: string, vx: int64, vy: int64, vc: int64) -> ChangeResult
pub fn swap_texture(store: HotReloadStore, name: string, img: Image) -> ChangeResult
pub fn snapshot(store: HotReloadStore, label: string) -> ChangeResult
pub fn rollback(store: HotReloadStore) -> RollbackResult
pub fn render(store: HotReloadStore, img: Image) -> RenderStats
pub fn demo_store() -> HotReloadStore
pub fn run_scenario(verbose: bool) -> ScenarioReport
```

### 4.22 `graphics/rt_probe.wang`

```wang
pub class RtProbeResult { { linked: bool; device_count: int64; extension_found: List<string>; error: string; }
pub fn make_result(linked: bool, device_count: int64, extension_found: List<string>, error: string) -> RtProbeResult {
pub fn no_loader_result() -> RtProbeResult {
pub fn rt_extension_names() -> List<string> {
pub fn project_names(advertised: List<string>) -> List<string> {
pub fn has_extension(result: RtProbeResult, name: string) -> bool {
pub fn probe() -> RtProbeResult {
```

### 4.23 `lib/be_stdlib.wang` (engine facade)

```wang
pub fn MathV3(x: float64, y: float64, z: float64) -> bmath.Vec3 {
pub fn MathV3Add(a: bmath.Vec3, b: bmath.Vec3) -> bmath.Vec3 {
pub fn MathV3Sub(a: bmath.Vec3, b: bmath.Vec3) -> bmath.Vec3 {
pub fn MathV3Scale(a: bmath.Vec3, k: float64) -> bmath.Vec3 {
pub fn MathV3Dot(a: bmath.Vec3, b: bmath.Vec3) -> float64 {
pub fn MathV3Cross(a: bmath.Vec3, b: bmath.Vec3) -> bmath.Vec3 {
pub fn MathV3Len(a: bmath.Vec3) -> float64 {
pub fn MathV3Norm(a: bmath.Vec3) -> bmath.Vec3 {
pub fn MathV3Lerp(a: bmath.Vec3, b: bmath.Vec3, t: float64) -> bmath.Vec3 {
pub fn MathClamp(v: float64, lo: float64, hi: float64) -> float64 {
pub fn MathLerp(a: float64, b: float64, t: float64) -> float64 {
pub fn MathRad(deg: float64) -> float64 {
pub fn MathMat4Identity() -> bmath.Mat4 {
pub fn MathMat4Mul(a: bmath.Mat4, b: bmath.Mat4) -> bmath.Mat4 {
pub fn MathMat4Translate(t: bmath.Vec3) -> bmath.Mat4 {
pub fn MathMat4Scale(s: bmath.Vec3) -> bmath.Mat4 {
pub fn MathMat4Trs(p: bmath.Vec3, r: bmath.Vec3, s: bmath.Vec3) -> bmath.Mat4 {
pub fn MathMat4Perspective(fov: float64, aspect: float64, near: float64, far: float64) -> bmath.Mat4 {
pub fn MathMat4Ortho(l: float64, r: float64, b: float64, t: float64, n: float64, f: float64) -> bmath.Mat4 {
pub fn MathMat4LookAt(eye: bmath.Vec3, target: bmath.Vec3, up: bmath.Vec3) -> bmath.Mat4 {
pub fn MathMat4Point(m: bmath.Mat4, p: bmath.Vec3) -> bmath.Vec4 {
pub fn MathMat4Dir(m: bmath.Mat4, p: bmath.Vec3) -> bmath.Vec3 {
pub fn MathSaturate(v: float64) -> float64 {
pub fn MathSmoothstep(a: float64, b: float64, x: float64) -> float64 {
pub fn MathIClamp(v: int64, lo: int64, hi: int64) -> int64 {
pub fn MathIAbs(v: int64) -> int64 {
pub fn MathIMin(a: int64, b: int64) -> int64 {
pub fn MathIMax(a: int64, b: int64) -> int64 {
pub fn CollSortI64(xs: List<int64>) {
pub fn CollSortString(xs: List<string>) {
pub fn CollUniqueSortedI64(xs: List<int64>, out: List<int64>) {
pub fn CollMapKeysSortedI64(m: Map<int64, int64>, out: List<int64>) {
pub fn CollMapKeysSortedString(m: Map<string, int64>, out: List<string>) {
pub fn CollScaleI64(xs: List<int64>, k: int64, out: List<int64>) {
pub fn CollClampF64(xs: List<float64>, lo: float64, hi: float64, out: List<float64>) {
pub fn CollMapI64ToString(xs: List<int64>, out: List<string>) {
pub fn CollCountAboveI64(xs: List<int64>, threshold: int64) -> int64 {
pub fn FmtI64(v: int64, width: int64, pad: string) -> string {
pub fn FmtHexI64(v: int64, width: int64, pad: string) -> string {
pub fn FmtFixed(v: float64, decimals: int64) -> string {
pub fn FmtFloat(v: float64) -> string {
pub fn FmtPadLeft(s: string, width: int64, pad: string) -> string {
pub fn FmtVec3(v: bmath.Vec3) -> string {
pub fn SerObject() -> json { return Json.Object(); }
pub fn SerArray() -> json { return Json.Array(); }
pub fn SerPutI64(o: json, key: string, v: int64) { Json.Put(o, key, Json.FromI64(v)); }
pub fn SerPutF64(o: json, key: string, v: float64) { Json.Put(o, key, Json.FromF64(v)); }
pub fn SerPutBool(o: json, key: string, v: bool) { Json.Put(o, key, Json.FromBool(v)); }
pub fn SerPutStr(o: json, key: string, v: string) { Json.Put(o, key, Json.FromString(v)); }
pub fn SerPut(o: json, key: string, child: json) { Json.Put(o, key, child); }
pub fn SerPushI64(a: json, v: int64) { Json.Push(a, Json.FromI64(v)); }
pub fn SerPushF64(a: json, v: float64) { Json.Push(a, Json.FromF64(v)); }
pub fn SerPushBool(a: json, v: bool) { Json.Push(a, Json.FromBool(v)); }
pub fn SerPushStr(a: json, v: string) { Json.Push(a, Json.FromString(v)); }
pub fn SerPush(a: json, child: json) { Json.Push(a, child); }
pub class YLine { indent: int64; text: string; } {  }
pub class YParsed { v: json; next: int64; } {  }
pub fn SerParse(text: string) -> json {
pub fn SerGetI64(j: json, path: string) -> int64 { return Json.AsI64(Json.Get(j, path)); }
pub fn SerGetF64(j: json, path: string) -> float64 { return Json.AsF64(Json.Get(j, path)); }
pub fn SerGetBool(j: json, path: string) -> bool { return Json.AsBool(Json.Get(j, path)); }
pub fn SerGetStr(j: json, path: string) -> string { return Json.AsString(Json.Get(j, path)); }
pub fn SerGet(j: json, path: string) -> json { return Json.Get(j, path); }
pub fn SerLen(j: json) -> int64 { return Json.Len(j); }
pub fn SerKeys(j: json) -> [string] { return Json.Keys(j); }
pub fn SerDump(j: json) -> string {
pub fn SerToJson(j: json) -> string { return Json.Stringify(j); }
pub fn SerFromJson(text: string) -> json { return Json.Parse(text); }
pub class Rng { s: int64; } {  }
pub fn RngNew(seed: int64) -> Rng {
pub fn RngNext(r: Rng) -> int64 {
pub fn RngNextFast(r: Rng) -> int64 {
pub fn RngInt(r: Rng, lo: int64, hi: int64) -> int64 {
pub fn RngFloat(r: Rng) -> float64 {
pub class Clock { t: int64; } {  }
pub fn ClockNew(ms: int64) -> Clock {
pub fn ClockNow(c: Clock) -> int64 {
pub fn ClockAdvance(c: Clock, dt_ms: int64) {
pub fn ClockNext(c: Clock, dt_ms: int64) -> Clock {
pub fn LogTrace(msg: string) { Log.Trace("be \{}", msg); }
pub fn LogDebug(msg: string) { Log.Debug("be \{}", msg); }
pub fn LogInfo(msg: string) { Log.Info("be \{}", msg); }
pub fn LogWarn(msg: string) { Log.Warn("be \{}", msg); }
pub fn LogError(msg: string) { Log.Error("be \{}", msg); }
pub fn LogSetAppender(kind: string) { Log.SetAppender(kind); }
pub fn LogSetFormat(format: string) { Log.SetFormat(format); }
pub fn LogSetClock(ms: int64) { Log.SetClock(ms); }
pub fn LogLevel() -> string { return Log.Level(); }
pub fn LogFields(msg: string, fields: json) { Log.InfoFields(msg, fields); }
pub fn PathJoin(a: string, b: string) -> string {
pub fn PathBase(path: string) -> string {
pub fn PathExt(path: string) -> string {
pub class IdGen { prefix: string; next: int64; } {  }
pub fn IdNew(prefix: string, start: int64) -> IdGen {
pub fn IdNext(g: IdGen) -> string {
pub fn BenchMathOps(n: int64) -> int64 {
pub fn BenchRngOps(r: Rng, n: int64) -> int64 {
```

### 4.24 `render/urp_pipeline`

```wang
pub class UrpAsset { { depth: bool; shadow: bool; tonemap: bool; bloom: bool; vignette: bool; ui: bool; post_volume: bool; width: int64; height: int64; stack: camera_stack.CameraStack; volume: post_volume.VolumeParams; }
pub class UrpScratch { { scene_img: image.Image; composed_img: image.Image; post_img: image.Image; final_img: image.Image; volume_scratch: post_volume.VolumeScratch; stack_scratch: camera_stack.StackScratch; scene_pixels: int64; }
```


### 4.25 `editor/shortcuts`

```wang
pub class KeyChord { { mods: int64; key: string; valid: bool; error: string; }
pub class ShortcutBinding { { chord: string; command_id: string; source: string; }
pub class ShortcutRegistry { { bindings: List<ShortcutBinding>; builtin_count: int64; custom_count: int64; conflicts: int64; }
pub class ShortcutStats { { total: int64; builtin: int64; custom: int64; conflicts: int64; }
pub class DispatchContext { { platform: string; scenes: List<string>; variants: List<string>; output: string; compress: bool; dry_run: bool; }
```


### 4.31 `web/local_storage + web/ws_bridge`

```wang
```


### 4.35 `ui/canvas_system`

```wang
pub class CanvasLayer { { id: int64; w: int64; h: int64; scale: float64; sorting_order: int64; mode: string; origin_x: float64; origin_y: float64; enabled: bool; }
pub class CanvasElement { { id: int64; canvas_id: int64; parent_id: int64; rt: canvas.RectTransform; kind: string; color: int64; text: string; visible: bool; clip: bool; rect: bmath.Rect; clip_rect: bmath.Rect; draw_rect: bmath.Rect; eff_visible: bool; }
pub class CanvasSystem { { canvases: List<CanvasLayer>; elements: List<CanvasElement>; order: List<int64>; batch: batch.BatchBuilder; layout_dirty: bool; last_calls: int64; last_drawn: int64; }
pub fn CanvasNew(w: int64, h: int64, scale: float64, sorting_order: int64, mode: string) -> CanvasSystem {
pub fn CanvasAddCanvas(sys: CanvasSystem, w: int64, h: int64, scale: float64, sorting_order: int64, mode: string) -> int64 {
pub fn CanvasSetOrigin(sys: CanvasSystem, canvas_id: int64, x: float64, y: float64) {
pub fn CanvasAddElement(
pub fn CanvasSetVisible(sys: CanvasSystem, id: int64, visible: bool) {
pub fn CanvasLayout(sys: CanvasSystem) {
pub fn CanvasHitTest(sys: CanvasSystem, px: int64, py: int64) -> int64 {
pub fn CanvasRoutePointer(sys: CanvasSystem, p: event.Pointer) -> event.UiEvent {
pub fn CanvasRender(sys: CanvasSystem, img: image.Image) -> int64 {
pub fn CanvasStats(sys: CanvasSystem) -> string {

```

### 4.36 `audio/audio_system`

```wang
pub fn AudioOkCode() -> int64 { return AUDIO_OK; }
pub fn AudioErrBadClipCode() -> int64 { return AUDIO_ERR_BAD_CLIP; }
pub fn AudioErrBadBusCode() -> int64 { return AUDIO_ERR_BAD_BUS; }
pub fn AudioErrBadVoiceCode() -> int64 { return AUDIO_ERR_BAD_VOICE; }
pub fn AudioErrFullCode() -> int64 { return AUDIO_ERR_FULL; }
pub fn AudioErrDuplicateClipCode() -> int64 { return AUDIO_ERR_DUP_CLIP; }
pub fn AudioErrBadFramesCode() -> int64 { return AUDIO_ERR_BAD_FRAMES; }
pub fn AudioPcmOne() -> int64 { return PCM_ONE; }
pub fn AudioPcmMin() -> int64 { return PCM_MIN; }
pub fn AudioPcmMax() -> int64 { return PCM_MAX; }
pub fn AudioPosOne() -> int64 { return POS_ONE; }
pub class AudioClip { { id: int64; sample_rate: int64; pcm: List<int64>; }
pub class AudioSource { { id: int64; clip: int64; clip_index: int64; looping: bool; volume: int64; pitch: int64; pan: int64; position: int64; bus: int64; spatial: bool; x: int64; y: int64; z: int64; }
pub class AudioListener { { x: int64; y: int64; z: int64; fx: int64; fy: int64; fz: int64; ux: int64; uy: int64; uz: int64; }
pub class AudioCap { { platform: string; backend: string; status: string; detail: string; }
pub class AudioSystem { { mixer: mixer.Mixer; capacity: int64; max_frames: int64; clips: List<AudioClip>; sources: List<AudioSource>; bus_gain: List<int64>; listener: AudioListener; out_bytes: List<int64>; total_clips: int64; total_played: int64; total_stopped: int64; mix_calls: int64; samples_mixed: int64; clamped_total: int64; bytes_written: int64; last_code: int64; last_error: string; }
pub fn AudioNew(capacity: int64, max_frames: int64) -> AudioSystem {
pub fn AudioLoadClip(s: AudioSystem, id: int64, sample_rate: int64, pcm: List<int64>) -> int64 {
pub fn AudioPlay(s: AudioSystem, clip_id: int64, bus: int64, looping: bool) -> int64 {
pub fn AudioStop(s: AudioSystem, id: int64) -> bool {
pub fn AudioSourceSetVolume(s: AudioSystem, id: int64, gain_q15: int64) -> bool {
pub fn AudioSourceSetPitch(s: AudioSystem, id: int64, step_q16: int64) -> bool {
pub fn AudioSourceSetPan(s: AudioSystem, id: int64, pan_q15: int64) -> bool {
pub fn AudioSourceSetSpatial(s: AudioSystem, id: int64, on: bool) -> bool {
pub fn AudioSourceSetPosition(s: AudioSystem, id: int64, x: int64, y: int64, z: int64) -> bool {
pub fn AudioSetListener(s: AudioSystem, x: int64, y: int64, z: int64,
pub fn AudioSetBusGain(s: AudioSystem, bus: int64, gain_q15: int64) -> bool {
pub fn AudioMix(s: AudioSystem, frames: int64) -> List<int64> {
pub fn AudioPlatforms() -> List<string> {
pub fn AudioCapabilityRecord(platform: string) -> AudioCap {
pub fn AudioCapability(platform: string) -> string {
pub fn AudioLastCode(s: AudioSystem) -> int64 { return s.last_code; }
pub fn AudioLastError(s: AudioSystem) -> string { return s.last_error; }
pub fn AudioCapacity(s: AudioSystem) -> int64 { return s.capacity; }
pub fn AudioClipCount(s: AudioSystem) -> int64 { return s.clips.Len(); }
pub fn AudioPlayed(s: AudioSystem) -> int64 { return s.total_played; }
pub fn AudioStopped(s: AudioSystem) -> int64 { return s.total_stopped; }
pub fn AudioMixCalls(s: AudioSystem) -> int64 { return s.mix_calls; }
pub fn AudioSamplesMixed(s: AudioSystem) -> int64 { return s.samples_mixed; }
pub fn AudioClamped(s: AudioSystem) -> int64 { return s.clamped_total; }
pub fn AudioBytesWritten(s: AudioSystem) -> int64 { return s.bytes_written; }
pub fn AudioBytes(s: AudioSystem) -> List<int64> { return s.out_bytes; }
pub fn AudioClipSampleRate(s: AudioSystem, id: int64) -> int64 {
pub fn AudioClipLength(s: AudioSystem, id: int64) -> int64 {
pub fn AudioClipSample(s: AudioSystem, id: int64, index: int64) -> int64 {
pub fn AudioSourceIsStopped(s: AudioSystem, id: int64) -> bool {
pub fn AudioSourcePosition(s: AudioSystem, id: int64) -> int64 {
pub fn AudioSourceVolume(s: AudioSystem, id: int64) -> int64 {
pub fn AudioSourcePan(s: AudioSystem, id: int64) -> int64 {
pub fn AudioSourceEffectivePan(s: AudioSystem, id: int64) -> int64 {
pub fn AudioStats(s: AudioSystem) -> string {

```

### 4.37 `core/engine_log`

```wang
pub fn LogOkCode() -> int64 { return LogOk; }
pub fn LogErrLevelCode() -> int64 { return LogErrLevel; }
pub fn LogErrFormatCode() -> int64 { return LogErrFormat; }
pub fn LogErrSinkRangeCode() -> int64 { return LogErrSinkRange; }
pub fn LogErrSinkDupCode() -> int64 { return LogErrSinkDup; }
pub fn LogErrSinkKindCode() -> int64 { return LogErrSinkKind; }
pub fn LogErrCapacityCode() -> int64 { return LogErrCapacity; }
pub fn LogErrRouteRangeCode() -> int64 { return LogErrRouteRange; }
pub fn LogErrRouteDupCode() -> int64 { return LogErrRouteDup; }
pub fn LogCallbackRingCode() -> int64 { return CbRing; }
pub fn LogCallbackFileCode() -> int64 { return CbFile; }
pub fn LogCallbackConsoleOutCode() -> int64 { return CbConsoleOut; }
pub fn LogCallbackConsoleErrCode() -> int64 { return CbConsoleErr; }
pub fn LogCallbackNullCode() -> int64 { return CbNull; }
pub class LogSink { { id: int64; kind: string; target: string; callback: int64; enabled: bool; capacity: int64; lines: List<string>; head: int64; count: int64; dropped: int64; }
pub class LogRoute { { id: int64; level: int64; module: string; substring: string; sink_id: int64; enabled: bool; }
pub class EngineLog { { min_level: int64; fmt: string; clock_ms: int64; seq: int64; sinks: List<LogSink>; routes: List<LogRoute>; scratch: List<int64>; scratch_len: int64; wrote: int64; gated: int64; unrouted: int64; emitted: int64; dropped: int64; flushes: int64; last_code: int64; last_error: string; }
pub fn LogLevelCode(level: string) -> int64 { return level_code(level); }
pub fn LogLevelName(code: int64) -> string {
pub fn LogClockText(ms: int64) -> string { return iso_utc(ms); }
pub fn LogCreate(min_level: string, fmt: string, clock_ms: int64, ring_capacity: int64) -> EngineLog {
pub fn LogAddSink(l: EngineLog, id: int64, kind: string, target: string, capacity: int64) -> bool {
pub fn LogRoute(l: EngineLog, id: int64, level: string, module: string, substring: string, sink_id: int64) -> bool {
pub fn LogWrite(l: EngineLog, level: string, module: string, message: string) -> bool {
pub fn LogSinkLines(l: EngineLog, id: int64) -> string {
pub fn LogSinkCount(l: EngineLog, id: int64) -> int64 {
pub fn LogSinkDropped(l: EngineLog, id: int64) -> int64 {
pub fn LogSinkCallback(l: EngineLog, id: int64) -> int64 {
pub fn LogDump(l: EngineLog) -> string {
pub fn LogFlush(l: EngineLog) -> string {
pub fn LogStats(l: EngineLog) -> string {
pub fn LogWritten(l: EngineLog) -> int64 { return l.wrote; }
pub fn LogGated(l: EngineLog) -> int64 { return l.gated; }
pub fn LogEmitted(l: EngineLog) -> int64 { return l.emitted; }
pub fn LogDropped(l: EngineLog) -> int64 { return l.dropped; }
pub fn LogUnrouted(l: EngineLog) -> int64 { return l.unrouted; }
pub fn LogFlushes(l: EngineLog) -> int64 { return l.flushes; }
pub fn LogLastCode(l: EngineLog) -> int64 { return l.last_code; }
pub fn LogLastError(l: EngineLog) -> string { return l.last_error; }
pub fn LogCapability(platform: string) -> string {
pub fn LogCapabilityFlag(platform: string) -> bool {
pub fn LogNativeOutputEnabled(platform: string) -> bool { return false; }
pub fn LogDefaultSink(platform: string) -> string { return default_sink(platform); }
pub fn LogCreateForPlatform(platform: string, min_level: string, fmt: string,

```

### 4.38 `animation/timeline + animation/animator`

```wang
pub fn FixedOne() -> int64 { return FixedScale; }
pub fn ToFixed(x: float64) -> int64 {
pub fn FromFixed(v: int64) -> float64 { return v as float64 / (FixedScale as float64); }
pub class Keyframe { { time_ms: int64; value: int64; }
pub class Track { { ok: bool; error: string; name: string; keys: List<Keyframe>; duration_ms: int64; weight: int64; }
pub fn TrackNew(name: string, times: List<int64>, values: List<int64>) -> Track {
pub fn TrackSetWeight(track: Track, weight_fixed: int64) -> bool {
pub fn TrackSample(track: Track, time_ms: int64) -> int64 {
pub class TimelineEvent { { time_ms: int64; id: int64; }
pub class EventTrack { { ok: bool; error: string; keys: List<TimelineEvent>; }
pub fn EventTrackNew(times: List<int64>, ids: List<int64>) -> EventTrack {
pub fn EventSample(ev: EventTrack, time_ms: int64) -> int64 {
pub class TimelineState { { ok: bool; error: string; time_ms: int64; loop: bool; speed: int64; duration_ms: int64; loops: int64; finished: bool; events: List<int64>; event_count: int64; events_dropped: int64; }
pub fn TimelineStateNew(duration_ms: int64, loop: bool, speed_fixed: int64) -> TimelineState {
pub fn TimelineStateWithEventCapacity(duration_ms: int64, loop: bool, speed_fixed: int64, capacity: int64) -> TimelineState {
pub fn TimelineAdvanceWithEvents(st: TimelineState, ev: EventTrack, dt_ms: int64) -> int64 {
pub fn TimelineAdvance(st: TimelineState, dt_ms: int64) -> int64 {
pub fn TimelineRestart(st: TimelineState) {
pub fn TimelineEventCount(st: TimelineState) -> int64 { return st.event_count; }
pub fn TimelineEventsDropped(st: TimelineState) -> int64 { return st.events_dropped; }
pub fn TimelineEventAt(st: TimelineState, i: int64) -> int64 {
pub fn TimelineEventList(st: TimelineState) -> List<int64> { return st.events; }
pub class Timeline { { ok: bool; error: string; duration_ms: int64; tracks: List<Track>; events: EventTrack; }
pub fn TimelineNew(duration_ms: int64) -> Timeline {
pub fn TimelineAdd(tl: Timeline, track: Track) -> bool {
pub fn TimelineSetEvents(tl: Timeline, ev: EventTrack) -> bool {
pub fn TimelineSample(tl: Timeline, st: TimelineState, out: List<int64>) -> int64 {
pub fn TimelineSampleSum(tl: Timeline, st: TimelineState) -> int64 {
pub fn TimelineSampleEvent(tl: Timeline, st: TimelineState) -> int64 {
pub fn PredAlways() -> int64 { return PAlways; }
pub fn PredParamEquals() -> int64 { return PParamEq; }
pub fn PredParamGreater() -> int64 { return PParamGt; }
pub fn PredParamLess() -> int64 { return PParamLt; }
pub fn PredInputEquals() -> int64 { return PInputEq; }
pub fn PredInputGreater() -> int64 { return PInputGt; }
pub fn PredInputLess() -> int64 { return PInputLt; }
pub fn PredParamTrue() -> int64 { return PParamTrue; }
pub fn PredInputTrue() -> int64 { return PInputTrue; }
pub fn PredParamFalse() -> int64 { return PParamFalse; }
pub fn PredInputFalse() -> int64 { return PInputFalse; }
pub fn PredNever() -> int64 { return PNever; }
pub fn PredCount() -> int64 { return 12; }
pub fn AngleDeltaFixed(a: int64, b: int64) -> int64 {
pub fn AngleMixFixed(a: int64, b: int64, alpha: int64) -> int64 {
pub class ChannelKey { { time_ms: int64; x: int64; y: int64; z: int64; angle: int64; }
pub class AnimChannel { { bone: string; property: string; keys: List<ChannelKey>; }
pub class AnimationClip { { ok: bool; error: string; name: string; duration_ms: int64; channels: List<AnimChannel>; }
pub fn ClipNew(name: string) -> AnimationClip {
pub fn ClipAddChannel(clip: AnimationClip, bone: string, property: string,
pub class SampleValue { { x: int64; y: int64; z: int64; angle: int64; }
pub class PoseChannel { { bone: string; property: string; x: int64; y: int64; z: int64; angle: int64; }
pub class AnimPose { { entries: List<PoseChannel>; count: int64; }
pub fn AnimPoseNew(capacity: int64) -> AnimPose {
pub fn PoseCopy(src: AnimPose, dst: AnimPose) {
pub fn PoseBlend(a: AnimPose, b: AnimPose, alpha: int64, out: AnimPose) {
pub fn ClipSamplePose(clip: AnimationClip, time_ms: int64, pose: AnimPose) -> bool {
pub fn AnimPoseCount(p: AnimPose) -> int64 { return p.count; }
pub fn AnimPoseAt(p: AnimPose, i: int64) -> PoseChannel {
pub class AnimNode { { id: int64; name: string; clip: AnimationClip; loop: bool; }
pub class AnimTransition { { from: int64; to: int64; predicate: int64; arg_key: string; arg_value: int64; blend_ms: int64; phase_align: bool; interruptible: bool; }
pub class AnimatorStateMachine { { ok: bool; error: string; nodes: List<AnimNode>; transitions: List<AnimTransition>; sentinel: AnimNode; }
pub fn MachineNew() -> AnimatorStateMachine {
pub fn MachineAddNode(m: AnimatorStateMachine, name: string, clip: AnimationClip, loop: bool) -> int64 {
pub fn MachineFind(m: AnimatorStateMachine, name: string) -> int64 {
pub fn MachineAddTransition(m: AnimatorStateMachine, from: int64, to: int64,
pub fn MachineNodeCount(m: AnimatorStateMachine) -> int64 { return m.nodes.Len(); }
pub fn MachineTransitionCount(m: AnimatorStateMachine) -> int64 { return m.transitions.Len(); }
pub fn MachineNodeAt(m: AnimatorStateMachine, i: int64) -> AnimNode {
pub fn NextState(ctrl: AnimatorController, input: Map<string, int64>) -> int64 {
pub class AnimatorController { { ok: bool; error: string; machine: AnimatorStateMachine; params: Map<string, int64>; layer_names: List<string>; layer_weights: List<int64>; current: int64; previous: int64; crossfade_left_ms: int64; crossfade_total_ms: int64; transition_count: int64; rejected_count: int64; }
pub class AnimatorState { { ok: bool; error: string; time_ms: int64; prev_time_ms: int64; pose: AnimPose; from_pose: AnimPose; to_pose: AnimPose; }
pub fn ControllerNew(m: AnimatorStateMachine, initial: int64) -> AnimatorController {
pub fn AnimatorStateNew(m: AnimatorStateMachine) -> AnimatorState {
pub fn ControllerSetParam(ctrl: AnimatorController, key: string, value: int64) {
pub fn ControllerGetParam(ctrl: AnimatorController, key: string) -> int64 {
pub fn ControllerAddLayer(ctrl: AnimatorController, name: string, weight_fixed: int64) -> bool {
pub fn ControllerSetLayerWeight(ctrl: AnimatorController, index: int64, weight_fixed: int64) -> bool {
pub fn ControllerLayerCount(ctrl: AnimatorController) -> int64 { return ctrl.layer_weights.Len(); }
pub fn ControllerLayerWeight(ctrl: AnimatorController, index: int64) -> int64 {
pub fn AnimatorUpdate(st: AnimatorState, ctrl: AnimatorController, dt_ms: int64,
pub fn AnimatorCurrent(ctrl: AnimatorController) -> int64 { return ctrl.current; }
pub fn AnimatorPrevious(ctrl: AnimatorController) -> int64 { return ctrl.previous; }
pub fn AnimatorCrossfadeLeft(ctrl: AnimatorController) -> int64 { return ctrl.crossfade_left_ms; }
pub fn AnimatorBlending(ctrl: AnimatorController) -> bool { return ctrl.crossfade_left_ms > 0; }
pub fn AnimatorTime(st: AnimatorState) -> int64 { return st.time_ms; }
pub fn AnimatorPose(st: AnimatorState) -> AnimPose { return st.pose; }
pub fn AnimatorStateName(ctrl: AnimatorController) -> string {
pub fn AnimatorStats(ctrl: AnimatorController, st: AnimatorState) -> string {
pub fn AnimatorBlendLayers(controllers: List<AnimatorController>,

```

### 4.39 `tools/srp`

```wang
pub class BuildStep { { id: string; kind: string; enabled: bool; deps: List<string>; params: Map<string, string>; }
pub class BuildContext { { input: string; output: string; platform: string; features: List<string>; dry_run: bool; }
pub class StepResult { { id: string; kind: string; status: string; note: string; bytes_before: int64; bytes_after: int64; }
pub class Artifact { { name: string; bytes: int64; producer: string; note: string; }
pub class BuildReport { { ok: bool; platform: string; dry_run: bool; step_results: List<StepResult>; artifacts: List<Artifact>; bytes_in: int64; bytes_out: int64; errors: List<string>; wrote: bool; output_file: string; }
pub class SrpPipeline { { steps: List<BuildStep>; }
pub class SrpScript { { context: BuildContext; pipeline: SrpPipeline; }
pub class PlatformCapability { { platform: string; known: bool; can_copy: bool; can_compress: bool; can_strip: bool; can_prune: bool; can_rename: bool; can_manifest: bool; can_sign: bool; can_package: bool; note: string; }
pub fn SrpIntText(v: int64) -> string {
pub fn SrpSplitCsv(text: string) -> List<string> {
pub fn SrpJoinCsv(xs: List<string>) -> string {
pub fn SrpParamsNew() -> Map<string, string> {
pub fn SrpParamSet(params: Map<string, string>, key: string, value: string) {
pub fn SrpStepNew(id: string, kind: string, enabled: bool, deps: List<string>, params: Map<string, string>) -> BuildStep {
pub fn SrpStepParam(step: BuildStep, key: string, value: string) {
pub fn SrpDepsNew(csv: string) -> List<string> {
pub fn SrpPipelineNew() -> SrpPipeline {
pub fn SrpStepAdd(pipeline: SrpPipeline, step: BuildStep) -> bool {
pub fn SrpFindStepIndex(pipeline: SrpPipeline, id: string) -> int64 {
pub fn SrpContextNew(input: string, output: string, platform: string, features_csv: string, dry_run: bool) -> BuildContext {
pub fn SrpContextFeature(ctx: BuildContext, feature: string) {
pub fn SrpKinds() -> List<string> {
pub fn SrpCapability(platform: string) -> PlatformCapability {
pub fn SrpOrder(pipeline: SrpPipeline, out_order: List<string>, out_error: List<string>) -> bool {
pub fn SrpReportText(report: BuildReport) -> string {
pub fn SrpManifestText(report: BuildReport) -> string {
pub fn SrpExecute(pipeline: SrpPipeline, ctx: BuildContext) -> BuildReport {
pub fn SrpFromText(text: string) -> SrpScript {
pub fn SrpToText(script: SrpScript) -> string {

```

### 4.40 `render/skybox + render/terrain + render/wind`

```wang
pub class Skybox { { w: int64; h: int64; top: int64; horizon: int64; bottom: int64; sun_x: int64; sun_y: int64; sun_z: int64; sun_color: int64; cloud_seed: int64; mode: string; ok: bool; error: string; }
pub fn SkyboxNew(w: int64, h: int64, top: int64, horizon: int64, bottom: int64) -> Skybox {
pub fn SkyboxSetSun(s: Skybox, x: int64, y: int64, z: int64, color: int64) -> bool {
pub fn SkyboxSetMode(s: Skybox, mode: string) -> bool {
pub fn SkyboxRenderTime(s: Skybox, img: image.Image, time: int64) -> int64 {
pub fn SkyboxRender(s: Skybox, img: image.Image) -> int64 {
pub fn SkyboxImage(s: Skybox) -> image.Image {
pub class Terrain { { w: int64; h: int64; heights: List<int64>; seed: int64; amplitude: int64; lod: int64; ok: bool; error: string; }
pub class TerrainSample { { ok: bool; height: int64; nx: int64; ny: int64; nz: int64; shade: int64; error: string; }
pub fn TerrainNew(w: int64, h: int64, seed: int64, amplitude: int64, lod: int64) -> Terrain {
pub fn TerrainSetLod(t: Terrain, level: int64) -> bool {
pub fn TerrainHeight(t: Terrain, x: int64, z: int64) -> TerrainSample {
pub fn TerrainHeightAt(t: Terrain, x: int64, z: int64) -> TerrainSample {
pub fn TerrainRender(t: Terrain, img: image.Image, x0: int64, y0: int64, vw: int64, vh: int64) -> int64 {
pub class Wind { { seed: int64; dir_x: int64; dir_y: int64; strength: int64; ok: bool; error: string; }
pub class WindValue { { ok: bool; x: int64; y: int64; strength: int64; error: string; }
pub class WindApplyResult { { ok: bool; vertices: List<float64>; moved: int64; error: string; }
pub fn WindNew(seed: int64, dir_x: int64, dir_y: int64, strength: int64) -> Wind {
pub fn WindSample(w: Wind, x: int64, y: int64, time: int64) -> WindValue {
pub fn WindApply(vertices: List<float64>, w: Wind, time: int64) -> WindApplyResult {

```
