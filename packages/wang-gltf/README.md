# wang-gltf

glTF 2.0 JSON resource loader in pure Wang:

- `Parse(text) -> Document`: asset header/version gate, scenes, nodes (matrix/TRS), meshes/primitives/attributes, accessors (min/max/sparse flag), bufferViews, buffers, PBR materials, textures/images/samplers, animations (samplers/channels), skins and cameras.
- `DecodeDataUri(uri) -> UriData`: base64 data URIs (`base64` only; percent-encoded URIs rejected).
- `DecodeAccessor(doc, buffers, index) -> AccessorData`: little-endian component decode for byte/ubyte/short/ushort/uint/float, byteStride, normalized integers, SCALAR/VEC*/MAT*, plus sparse substitution (with or without a base bufferView, strictly increasing index validation, normalized sparse values). Malformed or out-of-range sparse layouts return explicit errors (`invalid_sparse`, `bad_sparse_index`, `bad_sparse_count`, etc.).
- `ParseGlb(data) -> Glb`: GLB 2.0 container (header, JSON chunk with padding/NUL trim, optional BIN chunk, 4-byte alignment and bounds checks).
- `ResolveBuffer(doc, index, glbBin, externalBytes)` / `ResolveBuffers(doc, glbBin, external)`: data URI, GLB BIN chunk and host-supplied external buffer resolution with byteLength checks.
- `ReadIndices` for unsigned SCALAR triangle/line indices.
- `LocalMatrix`, `Multiply`, `WorldMatrices`: column-major TRS/matrix transforms.

Host loads external buffer URIs and passes byte buffers by index to `ResolveBuffers`. No file/network I/O.

## Loading a skinned character

Use [SkinnedAsset.wang](src/SkinnedAsset.wang) for a self-contained GLB 2.0 character and [SkinPose.wang](src/SkinPose.wang) for CPU sampling. The loader takes bytes. The caller owns file access, asset lifetime, clocks, looping, animation events and GPU upload. A failed import returns `ok == false`, a diagnostic in `error` and empty output arrays. Check the result before constructing a pose.

This example assumes a Wang entry in the package directory. It samples a clip, captures that pose and blends halfway back to rest.

```wang
import "src/SkinnedAsset.wang" as glb;
import "src/SkinPose.wang" as animation;
@Version("1")

fn Preview(data:bytes) {
    const asset=glb.Read(data);
    if (!asset.ok) { Io.Println(asset.error); return; }
    const pose=animation.TryNew(asset);
    if (!pose.ok) { Io.Println(pose.error); return; }
    if (!pose.Sample(asset,0,0.125,1.0)) { return; }
    pose.Hold();
    if (!pose.Sample(asset,-1,0.0,0.5)) { return; }
    const x=pose.Coordinate(asset,0,0);
    Io.Println("first vertex x={x}");
}
```

Share one read-only `Asset` across actors. Give each actor its own `Pose`. Keep the original asset paired with that pose, including across `Prepare` and `Commit`. After a reload, construct a fresh pose for the new asset. The `fingerprint` combines byte length and CRC32 to catch accidental swaps. It cannot authenticate assets or detect edits to arrays after loading.

### Import contract

- The input has one JSON chunk followed by one embedded BIN chunk. Body, hair and equipment can use separate meshes with a single shared skin. Each mesh must belong to exactly one node using that skin. Static meshes, unreferenced meshes, instancing and multiple skins fail import.
- The default scene must contain every mesh owner and the skeleton, directly or through ancestors. If the file defines scenes without selecting a default, at least one scene must contain the whole character. With no scenes, the loader uses all roots. Each scene must list unique roots.
- The loader concatenates triangles in source mesh index order, then primitive order within each mesh. This stays deterministic when nodes are reordered. Each primitive's indices are checked against its own vertex count and rebased to the combined vertex array. Unindexed triangles get sequential indices. The resulting arrays use one joint palette. They do not retain separate equipment slots or visibility controls.
- The loader rejects external buffers, declared glTF extensions (required or optional), morph targets, extra color or influence sets and non-opaque materials. The material path supports vertex colors, base color factors and embedded base color PNGs. Roughness, metallic properties, emissive shading and tangents do not drive this path.
- `nodes` preserves file indices. Iterate `order` for parent-first traversal, including non-joint ancestors. Roots have `parent == -1`. Every node stores ten local values in `trs`, ordered translation XYZ, quaternion XYZW and scale XYZ. A static `matrix` has sixteen column-major values and takes precedence over the identity TRS. Mixed matrix and TRS input, animated matrix nodes, cycles, repeated children and multiple parents are rejected.
- `joints[slot]` maps a skin palette slot to a node index. `inverse` has sixteen values per slot. Missing inverse binds default to identity. A FLOAT MAT4 accessor can contain extra matrices, but only the first matrix per joint in palette order is consumed. Used matrices must be affine and invertible. Skin joints must share a root.
- Positions and unit normals each use three FLOAT values per vertex. `bones` holds four palette indices from unsigned byte or unsigned short `JOINTS_0`. `weights` holds four nonnegative values from FLOAT or normalized unsigned byte/short `WEIGHTS_0`. Each nonzero sum is normalized. Out-of-range joints and zero sums are rejected. `colors` is RGBA from optional VEC3 or VEC4 `COLOR_0` multiplied by `baseColorFactor`. Missing color components and factors default to one.
- At least one clip is required. A track targets a node's `translation`, `rotation` or `scale` exactly once per clip. FLOAT scalar times are in seconds, finite, nonnegative and strictly increasing. Duration is the greatest final key time. Translation and scale use FLOAT VEC3. Rotation accepts FLOAT VEC4 or normalized signed/unsigned byte and short VEC4. Packed rotation keys are renormalized, preserving cubic tangent magnitudes. Unsupported targets, duplicate targets, invalid indices, non-unit rotation keys outside tolerance and mismatched output counts fail the import.

### Embedded base color textures

Use `pbrMetallicRoughness.baseColorTexture` with `alphaMode` omitted or set to `OPAQUE`. Each image must be a noninterlaced RGB8 or RGBA8 PNG in an embedded `bufferView` with MIME type `image/png`. Image URIs, JPEG, texture transforms, other UV sets as the texture source, normal maps, metallic-roughness maps, occlusion maps and emissive maps fail import.

When the GLB has textures, read the three parallel arrays on `Asset`.

| Array | Meaning |
| --- | --- |
| `uvs` | Two values per vertex from `TEXCOORD_0`, a VEC2 of finite floats or normalized unsigned bytes or shorts. Float values are preserved without clamping or flipping. Untextured primitives receive zeroes. |
| `triangleTextures` | One original texture index per triangle in the merged index buffer. A value of `-1` selects an untextured triangle. |
| `textures` | One `Texture` per source slot, in file order. `data` contains the original compressed PNG bytes. Identical byte ranges share storage. Treat them as read-only. |

All three arrays are empty on assets without textures. For a textured triangle, use the slot's sampler and multiply the sampled base color by the vertex `colors` value, which already includes the material factor. RGB and RGBA input both use opaque shading.

The `mag` and `min` fields default to linear filtering (9729) without mipmaps. Both accept nearest (9728) or linear. Minification also accepts mipmap modes 9984–9987. The renderer must supply those mip levels when requested. `wrapS` and `wrapT` default to repeat (10497) and also accept clamp to edge (33071) or mirrored repeat (33648).

Import checks the PNG signature, IHDR format, dimensions and header CRC. Each dimension must be 1–4,096 pixels. The texture slots together may use up to 16,777,216 pixels and 64 MiB of encoded bytes. Each slot consumes its own budget even when it shares a PNG. The caller must validate the remaining chunks and decode the image before GPU upload. A successful `Read` alone does not verify the image stream.

### Sampling and interrupted transitions

`TryNew(asset)` composes the rest pose and holds it. Inspect `pose.ok` and `pose.error` for the initialization result. A valid file can still produce a rest pose outside the GPU's float32 range when parent and child scales multiply. `New(asset)` asserts successful initialization, so use it only for assets whose rest pose has already been checked.

`Sample(asset, clipIndex, seconds, weight)` returns whether the new pose was published. Clip indices start at zero. Use `-1` for rest. Each track clamps to its first and last keys. Unkeyed properties come from the node's rest TRS on every sample.

| Interpolation | Sampling behavior |
| --- | --- |
| `STEP` | Keep the current key until the next key time. |
| `LINEAR` | Interpolate translation and scale linearly. Use shortest-arc spherical interpolation for rotation, with a normalized linear blend for nearly parallel keys. |
| `CUBICSPLINE` | Read incoming tangent, value and outgoing tangent per key. Apply the segment duration to the derivatives. Preserve quaternion signs and normalize the result. A degenerate quaternion fails the sample. |

Call `Hold()` once when starting or interrupting a transition. It captures the last published local transforms, including a partial blend. Increase the weight from zero for the held pose to one for the sampled target. Repeatedly calling `Hold()` during the same transition would move its starting point. Use the simulation's action time for hitstop and slow motion. Sampling a pose never fires combat events.

For playback that must advance a clock and a pose together, compute the candidate time and weight without changing the clock.

1. Call `PrepareBlend(asset, clipIndex, seconds, weight, useCurrentAsBlendOrigin)`. It samples, blends and composes the world and skin matrices in preallocated scratch buffers. Nonfinite components, degenerate rotations and transforms outside the finite float32 range fail here.
2. Set `useCurrentAsBlendOrigin` to `true` on the first sample of a transition, including an interruption. The current local pose becomes the new held origin only when publication succeeds. Pass `false` on subsequent samples to reuse it.
3. Call `PublishPrepared(asset)` on the same instance and asset, with no intervening prepare, hold or commit. Advance the clock and deliver events only on success. A failed attempt leaves the published local pose, held origin, world matrices and palette unchanged.

For simple staged sampling, `Prepare(asset, clipIndex, seconds)` evaluates channels and `Commit(asset, weight)` performs the blend from the held pose, validates the resulting matrices and publishes. A successful prepare alone does not guarantee that the composed transforms will fit. Each commit or publication attempt consumes its candidate, even when rejected. Prepare again before retrying. The two staged APIs cannot be mixed.

`world.data` contains one column-major matrix per source node. `palette.data` contains one per skin joint, computed as `world[joints[slot]] * inverse[slot]`. Feed this palette to the weighted vertex transform, then apply the actor's placement. Applying the mesh node transform again would move the character twice. `Coordinate(asset, vertex, axis)` returns one skinned model-space component for picking and tests. Supply a valid vertex index and an axis in 0–2.

### Bounds and verification

When a host needs metadata and a skinned asset, use `SkinnedAsset.ReadBundle(data)`. Check `bundle.asset.ok` before using `bundle.document`. A failure publishes neither partial geometry nor a usable document. The loader validates the JSON window and constructs one DOM for both metadata checks and typed fields. Dense geometry streams from the BIN into the final skin arrays. Sparse overrides still use the validated accessor decoder. `Read(data)` remains the asset-only entry point.

The loader admits up to 512 MiB per GLB and 128 MiB per JSON chunk, matching vbuilder. It checks the declared length before scanning the actual JSON window. Depth stays at 64, with up to 4,194,304 tokens and 8,192 bytes per token. Accessor and buffer-view tables each allow 262,144 entries. Other top-level arrays, inverse matrices and the sum of primitives each allow 65,536. These are ceilings. Storage grows with the actual input.

Before geometry decoding, the loader counts up to 4,194,304 vertices and 16,777,216 indices across primitives, charging every use of a shared accessor. Animations share 33,554,432 scalar slots, charging five per ordinary key and thirteen per cubic key. An individual accessor still has a ceiling of 16,777,216 scalar components. Key times cannot exceed 2,147,483 seconds. Input bytes, decoded arrays, metadata and temporary storage all consume memory. Import once outside the frame loop.

Each pose preallocates `62 × nodeCount + 32 × jointCount + 16` float64 slots for local, held, pending, world, palette and scratch data. This excludes collection overhead. Published buffers keep their identity across samples. Matrix range checks cover the model-space pose. The renderer is responsible for later actor transforms and vertex arithmetic.

From the BlackEngine repository root, run the focused suites with the local compiler and process guard.

```powershell
. ./scripts/guard.ps1
$wang = Get-Wang
Push-Location ./packages/wang-gltf
try {
    foreach ($name in 'Gltf','SkinnedAsset','SkinPose') {
        $suite = @('test',"tests/$name.test.wang",'--strict','-j','1','-v')
        Invoke-BeProcess $wang $suite 60
        Invoke-BeProcess $wang ($suite + '--native') 90
    }
} finally {
    Pop-Location
}
```

The macOS arm64 VM and native suites exercise [binary decoding](tests/Gltf.test.wang), [multi-mesh skinning, PNG metadata, UVs, packed keys, shared inverse binds and malformed input](tests/SkinnedAsset.test.wang), and [weighted skinning, independent actors, held transitions and interpolation](tests/SkinPose.test.wang). The multi-mesh fixtures check the colors, indices and animated positions of three primitives from two meshes, plus mixed textured and untextured triangles, shared PNG storage and sampler defaults. The [ChronoArena fixture](../../examples/ChronoArena/art/WarriorCheck.wang) also checks the original character's bind vertices and samples its clips through the CPU path. These checks do not measure GPU rendering or validate Windows, Linux or mobile targets.


## Explicit PositionMorph/1 CPU reference

`SkinnedAsset.ReadPositionMorph(data)` is a separate opt-in path for one
skinned mesh with exactly one dense FLOAT VEC3 POSITION target per primitive,
in the same concatenated vertex order as the base geometry. Existing
`Read`, `ReadBundle`, `Asset`, and ordinary inspector/renderer admission
still reject morph targets and mesh/node weights. The morph result is opaque:
there is no base-only Asset accessor that can silently discard the target.

The profile checks unique raw JSON keys, exactly one mesh owner, finite
single mesh/default weight (zero when absent) and optional node override,
one closed POSITION target, same accessor count, dense range and finite
delta. Extra delta storage grows only after the aggregate limit of 1,048,576
vertices (24 MiB of logical float64 components, excluding overhead) and
geometry/range checks. Explicit weights may be negative or exceed one;
nonfinite and composed float32-range overflow are refused, not clamped.
NORMAL/TANGENT targets, sparse targets, multiple targets, multiple meshes,
and animation channels targeting weights remain unsupported.

`Position(vertex, weight)` returns a detached checked local coordinate.
`PreparePalette(fingerprint, values)` admits and privately copies exactly
16 finite affine float32-range components per joint. It validates once, then
`CoordinateWithPalette(vertex, axis, weight, palette)` applies the position
delta before the existing four-influence column-major skinning formula.
The fingerprint is the existing length/CRC runtime hint, not security.
The matrix snapshot is caller-supplied, not a dynamic pose provider; this
stage does not claim rendering, normals/tangents, GPU or dynamic weights.

Official Mac ARM64 Wang 1.0.11 CWANG=0: strict ownership 8 modules / 258
functions / 61 structs. Three focused original synthetic tests passed
Source VM 3/3 and native 3/3 (six executions), including ordinary base
read and old explicit morph refusal, negative/extrapolated weights, initial
node override, multi-primitive mapping, nonidentity palette oracle, detached
palette and malformed input refusal. WBC had zero executed cases and three
unsupported (E_WBC_INCOMPLETE through DecodeAccessor/ReadF32); no fallback.
No full historical suite, installed package, actual vbuilder morph admission,
GPU/renderer or other-platform claim in this stage.


### Typed rest pose

`SkinPose.TryNewMorphRestPose(asset)` builds the palette with the existing
checked rest-pose factory, including node hierarchy and inverse binds.
`PositionMorphAsset.CopyRestRig()` returns only detached rest skeleton
metadata, with no geometry, deltas, textures or animation tracks. The
internal skeleton-only Asset is not returned and is not renderable.
The opaque rest-pose result owns a checked palette; its `Coordinate`
requires the morph asset, vertex, axis and explicit finite weight.
Changing a detached rig descriptor does not mutate the source or other poses.

Official Mac ARM64 Wang 1.0.11 CWANG=0: strict ownership 9 modules / 290
functions / 65 structs. The new selected rest-pose case passed Source 1/1
and native 1/1, with a nonidentity world transform and inverse-bind
oracle, detached metadata, independent poses, foreign and invalid
refusals. The preceding three PositionMorph cases were not rerun.
WBC retains the previous accessor graph limitation and was not rerun.
No animated pose, animated morph weights, renderer/GPU, installed package
or other-platform claim.


### Shared skeletal animation pose

`SkinPose.PrepareMorphAnimatedRig(asset)` copies the accepted skeleton and
skeletal TRS clips once into a private geometry-free rig shared among
actors. `TryNewMorphAnimatedPose(asset, rig)` owns independent existing
Pose buffers and a checked private palette. `Sample(asset, rig, clip,
seconds, blend)` stages the same existing skeletal pose before validating
and refreshing the fixed palette; publication uses the same rig. A
refusal retains the previous palette (an unexpected failed publish
restores it or invalidates the pose). `Hold()` retains the actor's
current blend origin. No new full rig, vertex or palette list is
allocated during each sample. The morph weight remains an explicit
`Coordinate(asset, vertex, axis, weight)` scalar: animated morph weights
and renderer integration are still separate.

Official Mac ARM64 Wang 1.0.11 CWANG=0: strict ownership 9 modules / 307
functions / 68 structs. The new shared-rig case and the affected prior
palette case each passed Source 1/1 and native 1/1 (four executions).
Two actors sample different times, blend from a held frame, refuse
invalid/foreign samples without changing the prior coordinate, and
validate detached clip data and in-place palette refresh. Prior WBC
accessor graph limitation was not rerun; no full historical suite,
actual multi-clip vbuilder handoff, animated morph weight, renderer/GPU,
installed package or other-platform claim.


### Animated POSITION morph weight reference (opt-in)

`ReadWeightAnimatedPositionMorph(data)` adds a separate
`PositionMorphWeights/1` CPU reference profile. It admits one mesh and
one mesh-owning node, one dense FLOAT VEC3 POSITION target per primitive,
and optionally one matching dense FLOAT VEC3 NORMAL target only when
every component is finite numeric zero. Nonzero NORMAL, TANGENT,
sparse/multiple targets and unsupported weight interpolation are refused.
Existing `Read`, `ReadBundle` and `ReadPositionMorph` keep their previous
admission rules. An optional weight channel per clip targets the exact
mesh-owning node, uses dense FLOAT SCALAR keys and LINEAR or STEP, and
extends the clip duration when its last key is later than the last TRS
key. Missing channels use the node weight override, mesh default, then
zero. `TryNewWeightAnimatedPose(asset, rig)` publishes the sampled weight
with the existing checked skeletal palette; invalid samples retain the
previous state, and `Hold()` captures the blend origin. The explicit
scalar pose API remains independent and intentionally overrides weights.
Deltas apply before skinning; no renderer/GPU admission is implied.

Official Mac ARM64 Wang 1.0.11 CWANG=0: strict ownership 9 modules / 332
functions / 72 structs. Two new cases (default precedence, separate
weight duration, STEP/LINEAR and blend/atomic refusal; zero NORMAL and
malformed refusal) and one affected old palette/refusal case passed
Source 3/3 and native 3/3. Prior WBC accessor graph limitation was not
rerun. Dedicated CLI strict ownership 17 modules / 482 functions / 97
structs and a native ARM64 build also passed. The genuine vbuilder
two-clip GLB (7644 bytes, SHA-256
`7fad02ebaceff4f9123bd380feed4a26b4778d4a24ea8ed6352a2efa284045ab`)
was consumed unchanged: each of Source and native produced three
matching positive coordinate samples and two expected nonzero refusals.
See [the developer CLI evidence](../../docs/gltf-import.md). No full
historical suite, installed package, renderer/GPU, nonzero normal morph,
or other-platform claim.


### Detached CPU upload staging

`PositionMorphAsset.CopyUploadGeometry()` copies the explicit weight-aware
profile's base geometry, deltas and topology at the existing desktop batch
limits. It carries no internal Asset, skeleton, clip or texture payload.
The headless `src/render/MorphUpload.wang` bridge uses the same existing
SkinBatches partitioner as ordinary skin rendering. Its opaque Plan owns
the original little-endian 80-byte base layout, a separate 12-byte
POSITION delta row, and 4-byte indices. Shared vertices crossing a draw
break duplicate both streams with the same local-to-source map. Each
batch retains its local-to-global palette and texture index. The combined
packed geometry is capped at 64 MiB, independent of the existing
importer limits; copies returned by its methods do not mutate the Plan.
The previous renderer and shader ABI are unchanged.

`PackActor(plan, pose)` builds a detached independent submission with the
sampled float32 scalar weight and three four-float affine rows per
batch-local joint, in the existing renderer's palette order (48 bytes
per joint, independent 64 MiB packed palette cap). Invalid source or
unrepresentable float32 values refuse. These are CPU reference allocations,
not a per-frame GPU submission mechanism, and do not prove general GPU
numeric parity. A future optional GPU stream must actually bind the
delta and scalar and verify all rendering passes.

Official Mac ARM64 Wang 1.0.11 CWANG=0: strict ownership 10 modules /
354 functions / 81 structs. Two new original tests passed Source 2/2
and native 2/2. A synthetic 224-byte BIN creates two triangles sharing
two vertices across the joint limit of two, with exact maps [0,1] and
[0,2]; the packed geometry is 576 bytes. Two independent actor weights
0.5 and 1 and their actual palette row translations 2 and 3 produce
vertex X values 3 and 5, matching the CPU oracle; detached data,
retained refusal and invalid partition controls passed. One affected
historical root SkinBatches test attempt was refused before execution
by the existing unrelated root module alias `archive` (E_MODULE_ALIAS_CASE);
the new cases use the actual factored partitioner. WBC was not rerun.
No actual GPU, texture upload, render pass, installed package or other
platform claim.
