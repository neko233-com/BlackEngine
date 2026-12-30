# BlackEngine 0.5.x: production capability and verification plan

Current target: **BlackEngine >=0.5.0, official Wang 1.0.11**. Existing
released source tags are immutable. Module package versions remain
independent. Current source declarations and exact Git lock selection are
distinct from actual backend and target qualification.

## What is currently released

- [v0.5.0](https://github.com/neko233-com/BlackEngine/releases/tag/v0.5.0)
  exact source bbf0a044d79efae27a9ee8a3a1170c95be8c83d3, tree
  483e54468593ace5162c961ed196d99e7ddd2b07. Actual Mac ARM64/Linux x64
  Headless and Web Dungeon NodeProof, target-scoped receipts and hashes.
  No Full editor, browser presentation, Windows/mobile or physical
  device qualification. Prior Full Latest v0.4.13 is historical.
- [Production roadmap](docs/production-roadmap.md): previous source and
  platform receipts remain historical evidence against their exact
  earlier toolchain/source. Do not carry them forward as current Full
  1.0.11 qualification.
- Each package declares its Wang version and engine requirement in
  adjacent validated sidecars. Real module dependency versions and
  immutable source selections remain in wang.toml/wang.lock. No ignored
  metadata field, legacy compiler fallback or silent raw-path substitute.

## Capability inventory and next actual acceptance

| Domain | Existing source authority / verified scope | Next necessary acceptance (not yet implied) |
|---|---|---|
| Scene, world, entity/component lifecycle | src/core/Scene, SceneFormat; packages/wang-ecs; scene-flow and save-system packages. Historical BEM3 and editor receipts. | Current exact scene hierarchy, component add/remove, serialization/GUID, prefab instancing, change tracking and deterministic lifecycle; bounded streaming chunks and rollback after invalid data. |
| Rendering 2D/3D | src/render, src/graphics, RenderGraph, ShaderGraph, PostFX, APV, SRP, PBR, shader2d. Actual qualified pure RenderGraph8, PostFX9, ShaderGraph11 cases in three modes; independent source package scopes released. | Typed frame/resource/texture authority, actual D3D12/Metal/Vulkan/WebGPU/WebGL2 backend parity, color/sRGB/HDR/alpha, material and GPU resource retirement, headless software reference and physical presentation separately. |
| Lighting/GI/shadows | RealtimeGi, RealtimeGiTransport/Scene/Wire/Clipmap/TileCache; VirtualShadowMap; current bounded CPU transport, exact wire, progressive tiles, and separate real headless M4 compute proof. Opt-in CPU scene Pipeline GI actual 3 new +6 original +1 direct baked each3 and unchanged default fixture RGB, linked Player exact canonical source strict995/32 and original Source/native1 each, WBC unsupported; Editor still held; candidate-only real Metal field→same CPU Pipeline proof two synthetic frames; bounded crowd/edit journal and transactional batch actual (cap16 and rollback), case-specific native timing, no default GPU renderer. | Integrate certified source into typed renderer/provider, multiple levels/streaming, dynamic lights and containment, numerical/pixel parity, frame/memory budget. No GPU or Full provider inference from CPU or dev harness. |
| Physics, collisions, navigation | src/physics, src/scene, wang-spatial, wang-pathfinding, fixed/ecs. Current pathfinding and behavior tree small pure scopes qualified. Physics2d/Core/3d headless source actual official Linux x64 15/16/17 each Source/WBC/native (48×3) and strict all6; [scope receipt](docs/physics-source-qualification.md), no physical provider or portable Physics2d/Core/3d yet. SpatialIndex/Water sole-source named packages now exact 16/6 cases each Source/WBC/native (including original root linked tests), independently installed shared source graph strict217/3 marker, [SpatialIndex0.1](https://github.com/neko233-com/BlackEngine/releases/tag/spatial-index-v0.1.0) and [Water0.1](https://github.com/neko233-com/BlackEngine/releases/tag/water-v0.1.0), default 240-tick WaterReplay Source/native parity. Other utilities StaticSweep3/VehicleMotion6 each all three modes; no standalone graph or physical claim. | Deterministic fixed-step 2D/3D broadphase/narrowphase, triggers, rigidbody/contact, ray/shape query, character/controller, nav rebuild/obstacles, regression/replay exact results, no huge real test data. |
| Animation and particles | src/animation, skinned-mesh, spine43, stable Spine2D v1.1.0, action-timing, damage-motion, vfx/player-emitter/VFXGraph. Selected Spine43 and PlayerEmitter source cases actual, package entry authority still separate. [Timeline0.1.0](https://github.com/neko233-com/BlackEngine/releases/tag/timeline-v0.1.0) and [Animator0.1.0](https://github.com/neko233-com/BlackEngine/releases/tag/animator-v0.1.0) sole original pure source now independent, actual 24 combined original plus two package cases each Source/WBC/native, strict128/3 independently installed source/API marker; broader Cinematic/Preview/PhysicsDebug legacy graph not qualified. | Pose/skinning, shared pose texture, CPU interaction/GPU visualization, UI particle clipping/batches, stable resource formats and fail-closed unsupported features; actual device/backend/readback and high-density workload metrics. |
| UI, text, input | src/ui, src/input, GridLayout, touch-framework, TextAnimation v0.2.0 Unicode17, typed DrawList stable source; GUI provider migration ongoing. | Typed visible window/control/resource ownership, keyboard/IME/clipboard/pointer routing, accessibility, Unicode shaping and strong CJK/Latin quality at DPI/zoom, actual native/CPU/GPU parity and long-frame memory. Raw legacy GUI is not current qualification. |
| Audio and devices | src/audio, wang-audio, typed MediaDevices/AudioInput/AudioOutput/MotionCapture/CameraCapture/TeamVoice independent source scopes; synthetic fixtures, no hardware permission. | Real mixer/render clock, bounded queues/latency, voice/resampling, callback/driver ownership, permission/hotplug/device selection and per-platform physical tests separate. |
| Gameplay, networking, state | src/game, wang-replay, action-timing, damage/Stat/Buff/Timer/FSM/Loot/Inventory, NetSync and templates. Independent source and deterministic headless demo scopes qualified. Mono gameplay six own scoped stable tags, Inventory/Camera2D0.1.1, ECS/Replay/Spatial0.1.0 (4×3) and SaveSystem/SceneFlow0.1.0 (9×3), each exact shared-tag installed aggregate source/API proof; Fixed/Noise/TimerWheel0.1.0 2/1/2 cases all modes and installed shared marker, Input0.1.1 6 cases all modes and exact installed marker. Not a complete network/device acceptance. | Replay/rollback with exact tick/seed, interpolation and network backpressure, authenticated transport/session limits, snapshot integrity and save migration policy. Real connected clients separate from loopback or Node proof. |
| Assets, import and packages | src/assets, asset-library, WangImage/AV, Fbx/Gzip/SimdPolicy, Tiled/Gltf/Mmd/Aseprite. SimdPolicy sole source plus Gzip8 actual; Fbx cohort Source/native26, WBC23 with three FbxStream file-handle methods unsupported. AssetAudit0.1.0 original 8 cases plus corrected 2 capacity/precedence cases all three modes and separate installed strict/API marker; the original 65,537-row WBC timeout now passes after bounded early preflight. | Sole source reusable package graph with actual Wang get/locks, large-file streaming checked offsets, GUID incremental import, compiler-driven canonical names, reject unsafe paths/unknown dependencies; no copied nominal module implementations. |
| Editor, tooling, profiling | editor/src, src/editor, src/agent, tools/be.wang, IDE integrations, DCC/asset tools. Current headless command/IDE pure scopes, prior historical Full. | Current typed editor graph, scene/game view, Inspector/Undo, asset browser, fonts, Dev/Release debug authority, profiler budgets and reproducible CLI/agent workflows. Native real visible editor verification independent. |
| Build, deployment, hot update, security | root wang.toml and exact lock, target compiler receipt lock, headless release, Web SDK/NodeProof; historical platform scripts retained fail-closed on stale authority. | Exact candidate/toolchain/module/source custody, atomic package/signature, import/link/runtime isolation, verified SDK and staged hot-update rollback; Windows x64/ARM64/mobile/actual browser and all installers only on actual target receipts. |
| Game capture, distribution and automation | [ScreenRecording root0.2.0](https://github.com/neko233-com/BlackEngine-extension-ScreenRecording/releases/tag/v0.2.0) owns bounded game ring, detached crop/replay/highlight, read-only source+clock, random read without ack. [Data-only PNG export0.2.0](https://github.com/neko233-com/BlackEngine-extension-ScreenRecording/releases/tag/export-v0.2.0) exact new-only file, actual 78-byte synthetic PNG across three modes; external shared-ref graph strict376/17 and representative 1×3. [Capture adapter0.1.0](https://github.com/neko233-com/BlackEngine-extension-ScreenRecording/releases/tag/capture-adapter-v0.1.0) actual live [CaptureTap0.2.1](https://github.com/neko233-com/BlackEngine/releases/tag/capture-tap-v0.2.1) lease+common clock to bounded copy before caller release; package/independent installed external2×3 each, no physical GPU. Separate [wang-screen-recorder](https://github.com/neko233-com/wang-screen-recorder) desktop authority. [Video export0.1.0](https://github.com/neko233-com/BlackEngine-extension-ScreenRecording/releases/tag/video-v0.1.0) actual bounded CFR MJPEG+explicit PCM16, prior encoding2×3 and affected atomic-new AVI file1×3, independent installed zero-start Clip.ReadAt caller with [Audio0.7 direct Q31 conversion](https://github.com/neko233-com/wang-audio/releases/tag/v0.7.0) actual1×3, video-only audio refusal. [Clip export0.1.0](https://github.com/neko233-com/BlackEngine-extension-ScreenRecording/releases/tag/clip-export-v0.1.0) exact nonzero CFR interval, explicit normalized output/cross-packet Q31→PCM16 and tail-trim opt-in; Mac2×3 and independent installed1×3, exact 4222-byte AVI/1601 PCM sample frames, one explicit fractional tail trim, refusal and cursor unchanged. [Highlight0.1.0](https://github.com/neko233-com/BlackEngine-extension-ScreenRecording/releases/tag/highlight-v0.1.0) exact source/feed/portrait-landscape crop and bounded UTF8 metadata-only captions, explicit atomic-new manifest (no AVI publication), Mac3×3 and independent installed1×3; [Video0.1.1](https://github.com/neko233-com/BlackEngine-extension-ScreenRecording/releases/tag/video-v0.1.1) bounded ≤1MiB digest windows with actual 1MiB+3 control/unchanged AVI and separate installed1×3. [Distribution0.1.0](https://github.com/neko233-com/BlackEngine-extension-ScreenRecording/releases/tag/distribution-v0.1.0) actual own-game mark detachment, explicit local AVI→JSON pair with partial collision receipt and raw CallerLive route, Mac4×3 and independent HUD1×3 exact installed source; no encoded live transport, physical capture or multi-file atomicity. [LiveAdapter0.1.0](https://github.com/neko233-com/BlackEngine-extension-ScreenRecording/releases/tag/live-adapter-v0.1.0) actual pure2×3 and independent installed1×3; [raw localhost](https://github.com/neko233-com/BlackEngine-extension-ScreenRecording/tree/3dec6752f9f36b6e64e12ca743a6a48745194ddd/examples/game-live-loopback) actual native VP8 16×16 two frames PTS0/66ms, explicit 33ms pressure drop and real peer ACK/final EOF; [secure localhost](https://github.com/neko233-com/BlackEngine-extension-ScreenRecording/tree/1409dae70427bee7689774c87af9f591e5932772/examples/game-live-secure-loopback) actual independent eight exact tag graph strict895/39 and native TLS1.3 same frames, cumulative ACK and reciprocal close notification, cancel before media. No physical capture, audio streaming, external broadcast or production performance. [A/V Timeline0.1.0](https://github.com/neko233-com/BlackEngine-extension-ScreenRecording/releases/tag/av-timeline-v0.1.0) bounded own-game VP8 plus caller-supplied preencoded Opus TOC/duration only, exact rational 48k sample/µs order, pressure retry and explicit gaps, no silent audio-only/video-only finish. Actual Mac3×3 and representative independently installed exact CameraFeed source1×3, strict1140/54. No PCM audio encoder/decoder, content correspondence, mux, capture or external distribution claim. Actual external distribution, mixing and physical capture remain separate. | Real typed RenderGraph GPU provider, audio/device sample-clock and permission, captions/clean/HUD/camera overlays, portrait/landscape resampling, complete encoder/mux/files and opt-in live sink; no automatic external sharing/private screen/mic capture. Actual physical target/device, codec and distribution proof separate from pure tests. |

## Prioritized 0.5.x execution

1. **Authority and targets**: complete current scoped module/toolchain pins;
   first-class package dependencies and exact locks; preserve stable
   released artifacts. Resolve true Wang platform and WBC ownership/runtime
   gaps, then actual platform-specific gate. Do not require unsupported
   targets for already-qualified source scopes.
2. **Reusable runtime DAG**: assets/codecs and scene authority, physics,
   animation/particles, input/audio, network/rollback. Relocate single
   sources with compiler-semantic import plans and all resolved reverse
   edges, then exact installed consumer proof. Do not make package entries
   that silently escape roots or pretend siblings are exports.
3. **Typed visible editor and rendering**: move current raw consumers to
   typed graph/provider, high-quality text, deterministic graphics/capture
   ownership, UI and actual target parity. Existing headless and source
   module proofs remain intact; raw legacy path is not a fallback.
4. **Distribution and game capture**: independent desktop source consent
   and own-game capture boundaries. Bounded screenshot/replay/highlight
   buffers, real encoder/mux/local export, opt-in live sink, agent-friendly
   Dev/Release control, no implicit posting or permissions.
5. **Production acceptance**: build actual target, strict and affected
   Source/WBC/native contracts; separate physical/device/visible/scalability
   tests and signed release. Record counts and source/target receipts, not
   estimated percentages. Small mathematical or bounded fixtures for large
   extent semantics; no artificial large data or paid private CI for
   routine work.

## Maintainer evidence rules

Use current exact official compiler/asset receipt, source commit/tree,
manifest/lock and sidecar checks. Test only affected graphs; when a platform
or backend fails, retain raw diagnostics and no skip/zero-test/old compiler
fallback. Document previous passing cases and separately rerun only genuine
affected corrections. A desktop, mobile, browser, physical device,
production throughput or global package claim requires its own actual
evidence. Never move immutable tags or rewrite old signed artifacts.

---

## Historical pre-v0.5.0 checklist (preserved verbatim; superseded current-status wording)

# BlackEngine v0.5.0 release plan

Target: stable **v0.5.0** on exact officially released Wang **v1.0.11**, then 0.5.x patch maintenance. Current public stable remains v0.4.13; root preview version remains 0.4.14-preview.1 until final coherent source freeze. No old Wang compatibility or false target qualification.

- [x] Main repository: every tracked Wang manifest has exact required Wang declaration and strict BlackEngine minimum `>=0.5.0`. These declarations are not source qualification.
- [ ] All first-party public package repositories: declare Wang exact and engine minimum `>=0.5.0` beside each actual Wang manifest; independently qualify canonical dependency graph, strict ownership and supported Source/WBC/native tests. Keep independent package versions and immutable Git pins. No private `be-*` publication.
- [ ] Source tooling and package graph: canonical Pascal imports, checked semantic per-owner migration, verified exact current official target compiler and no stale lock fallback. Multiple module version constraints are real Wang manifest edges; exact selected versions, source commit and hashes are receipt/lock evidence, never inferred from the default range. Mixed local/Git manifests must use a supported exact graph; no fabricated v3, no dropped dependency.
- [ ] Stable wang-gui release compatible with Wang 1.0.11, independently verified immutable tag/commit and exact sibling/font/license resources; migrate all editor, runtime, template and example consumers together. Root/editor Spine2D dependency requires canonical current source, exact verified immutable pin, tested synthetic behavior (not physical GPU).
- [ ] Target release identity: actual version-coupled root `wang.toml`, `src/main.wang`, `src/tools/BuildCli.wang`, `src/tools/RemoteBuildServer.wang`, `src/tools/SelfUpdate.wang`, manifests/docs and release notes updated as one reviewed freeze. Preserve historical preview rejection tests and old releases/tags. Never globally replace old version strings in fixtures.
- [ ] Strict affected source checks and exact inventory tests; after coherent engine source one native primary suite, editor/CLI/GUI/physics/rendering behavior as actually supported. Keep synthetic and physical-provider evidence distinct. Do not imply GUI visibility or device support from source-only tests.
- [ ] Packaging: verify the two exact sidecars and actual root engine version against current official Wang compiler/host/runtime/embed/SDK target receipts and hashes before acquisition; preserve existing old release locks until valid replacement assets exist. Current old 1.0.10 editor/platform locks deliberately refuse distribution. Current release script expects native Windows x64 ZIP/MSI and Apple Silicon Mac ZIP; AGENTS also requires actual DMG and install scripts/receipts. Align artifact names (`-Full`), distribution schema, signed/verified checksum inventory and installer/rollback evidence to the actual native outputs before publication. Never substitute a target or claim mobile/Web/native support from another backend. Use only free standard public runners where authorized, and no user checkout mutation.
- [ ] Publish exact source tag v0.5.0 and only actually verified release assets, after reviewed source/target/artifact custody; no release/tag move or unsupported platform binaries. Global Latest or full platform claims require matching scope. If a narrower phased release is selected, label it explicitly and retain missing-target blockers.
