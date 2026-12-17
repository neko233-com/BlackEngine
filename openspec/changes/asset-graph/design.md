## Context

Keep BE4 signing, rollout, anti-downgrade, chunk validation and commit protocol unchanged. BPK2 extends the catalog only. Clients without support reject it.

## Goals / Non-Goals

Resolve many shared packages, optionally selecting a different named root per installed profile. Supports one active scene/tint/texture/optional audio set. Not simultaneous scene streaming, executable scripts or arbitrary GPU resource kinds.

## Decisions

- Same signed BE4:<version>:<sha256>:<sig> and <sha256>.becat. BPK1 retains 8192 byte cap. BPK2 catalog cap **262144** bytes (raise transport and durable record limits with overhead); ASCII, LF only, NO final LF. Reject non-ASCII, empty lines, extra fields. 1 header + at most 512 node rows total.
- Header **BPK2:<rollout>:<default>**, rollout canonical decimal 0..10000. All IDs (assets, packages, references and default) match **[a-z][a-z0-9_-]{0,31}** exactly; one shared namespace.
- Asset row **A:<id>:BE1|BE2|BE3|BE5:<length>:<hash>,...** (one kind only), identical length/hash/count checks to BPK1. Asset and package rows may interleave.
- Package row **P:<id>:<ref>,<ref>,...** contains 1..32 distinct earlier IDs only. No repeated direct reference, unknown, forward, self or duplicate node. Resolve bottom up to map kind → asset ID. Diamond sharing the same asset ID is allowed; any two different IDs for one kind in a closure are invalid, even if contents identical. Validate every row even if unselected, no recursive expansion. Partial packages are valid dependencies. No requirement to reach every row.
- The default must name a complete package with BE1/2/3 and optionally BE5; if **-AssetGroup** nonempty the selected ID must also be a complete package. Parse all metadata, but fetch/pin only selected chunks in BE1,BE2,BE3,BE5 order. Empty selection follows signed default, which can change on a higher version. Nonempty selection rejects BPK1, invalid or missing selection must not silently fall back. Scope accepted state to the selector: Android/iOS/Web include nonempty selector in cache identity; Windows bind selector to cache (reject mismatches; separate cache/profile per selector). No same-version mutation.
- Tool parameter **[string]$AssetGroup**. Android/Web/iOS build only with -Bundle; Windows via installed update-bundle.ps1, not player build. Preserve normal default behavior. Rollout/selection is not access control.
- Publisher API **tools/publish-bundle.ps1 -Graph assets/player.graph.json -Version 1 -Signer $key -OutDir ...**; no Rgb/Mesh/Texture/Audio arguments in graph mode. Source JSON **{"format":"blackengine.graph/1","default":"main","assets":{"tint":{"rgb":"F45B40"},"scene":{"scene":"player.scene.json"},"tile":{"texture":"player.texture.json"},"music":{"audio":"player.audio.json"}},"packages":{"base":["tint","scene","tile"],"main":["base","music"],"quiet":["base"]}}**. IDs ordered independently of source order; references set-like. Local tools reject traversal, links, ambiguous input and dependency cycles before signing.

## Risks / Trade-offs

tools/player.ps1 also accepts -Graph with optional -AssetGroup to bake a selected profile (even offline). With -Bundle, forward the explicit selector to the update host too. Never combine -Graph with individual source arguments. A baked tint sets entity 1's base color, the same entity that consumes BE1 on the GPU. Missing BE5 means no embedded bank in that profile.

Every BPK2 occurrence of a chunk digest MUST imply the same byte count (including final chunks), even across unselected assets. Repetition of an identical chunk with the same length is valid. Absence of BE5 retains the BE4 rule of resetting to the embedded bank, or silence when none is embedded.

Larger metadata is bounded; active payload budget is unchanged. Test malformed graphs before committing or fetching chunks, selective transfer, offline recovery, signed default change, and real rendered behavior where hardware is available. Apple export is not device proof.
