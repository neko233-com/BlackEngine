## Context

Keep the 11-float interleaved layout and existing BE4, BEP2, BE2, BE3 signatures, chunk and budget limits. Retain single images as one-layer resources.

## Goals / Non-Goals

Multiple surfaces in one draw; no per-frame uploads or descriptor rebinding per node. Not a general PBR shader graph. Only planar UV, RGBA8, linear repeat, no mip chain.

## Decisions

- Node JSON optional **layer** integer 0..64 (0 untextured), **spin** boolean, **tint** boolean. Defaults layer 1 and both true on ID 1, 0/false/false elsewhere. BE1 replaces albedo only for tint-enabled vertices. Angle applies only with spin. UV and lighting unchanged.
- BE2 float lane 10 exact integer codes: **0** plain, **1** layer 1 with spin+tint, **256..515** inclusive decodes n=code-256; layer=floor(n/4); spin=n%2; tint=floor(n/2)%2. Reserved 2..255, negatives, nonintegers and >515 are invalid. All three codes per triangle MUST match. Emit 0 or 1 for those special cases. No other attributes change. Layer 0 disables sampling; 1..64 samples GPU array index layer-1. Never sample out of range.
- BE3 **BTX2** ASCII magic bytes 0..3 then little endian uint16 width at 4, uint16 height at 6, uint32 layers at 8. Width and height 1..2048 each, count 2..64, total texels <=4194304 (check BEFORE multiplying in narrow types). Then exactly width*height*layers*4 straight RGBA8 tightly packed in increasing layer order. Max 16777228 bytes as before. BTX1 retains u32 width + u32 height, depth 1, white fallback depth 1. Use native GPU texture arrays for both including fallback.
- Authoring **{"format":"be.layers/1","layers":[{"id":1,"source":"player.texture.json"},{"id":2,"source":"stone.texture.json"}]}** in a .json texture slot; IDs exactly 1..N in order, one PNG or palette per layer relative to the descriptor, same dimensions. No nesting/links/parent paths. Shared fixture **assets/layers.graph.json** default main and alternate night, both have 2 layers; **assets/layers.scene.json** hero ID1 normal code 1; peak ID2 static layer 2 code 264; small and floor untextured. Main vs night only layer 2 pixels change. No audio change. Agent tests may also use their own handcrafted fixtures.
- Signed BE4/BPK1 or BPK2: validate scene max layer <= texture depth **before committing signed cache or player state**. Reject mismatch even if both payloads individually valid. This applies to publisher and each host. Do not replace last good, and revalidate offline. Embedded pair must also be checked. Swaps involving multi-layer geometry require whole bundle mode. Independent signed BE2 channel MUST reject scene max layer >1. Independent BE3 may install any valid texture array; do not allow independent feed configuration for an embedded scene needing >1 layers. Windows independent files must never cause GPU out-of-range access; keep previous on incompatible updates or resets. Legacy single-texture operations still work.
- Windows updater tools/update-bundle.ps1: root provides **& "$PSScriptRoot/update-player.ps1" -Scene -ValidatePayload $mesh -PairedTexture $texture** to verify combined pair (call before accepted pointer); pure -Scene -ValidatePayload without -PairedTexture still allows all layers for BE4 preflight. Windows host also validates on GPU staging. The Windows MSI includes both validation scripts.
- Windows and Android share tools/android/shaders/player.vert and player.frag, with sampler2DArray and the same detailMap uniform and vertex attributes.

## Risks / Trade-offs

A single array has equal layer sizes, bounded by existing bytes. Geometry and textures must not be independently accepted when a new slot would be missing. Tests must prove selective visible layer changes, not just decoder success. Device results and Apple export are separate.
