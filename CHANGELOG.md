# Changelog

## 0.5.0

- Target Wang 1.0.11 and BlackEngine minimum module version >=0.5.0; package versions remain independent.
- Canonical root source and exact immutable Spine2D v1.1.0 dependency lock; verified software CLI preview and actual focused EAC correction, and a scoped synthetic Web gameplay proof.
- First 0.5.0 release candidate is Headless only, with native target-specific package qualification, receipts and checksums required before publication. Full desktop editor/installer, Windows and mobile binaries, physical browser/GPU/device validation and global runtime lock replacement are separate unqualified scopes. No old compiler fallback.

## 0.4.14-preview.1

- Detect optional SIMD for decompression and desktop texture uploads. Run `be simd` to check the selected path or set `BLACKENGINE_SIMD=off` to use scalar loops.
- Open the project hub at launch. Create a 2D or 3D project or choose a folder, `project.toml` or an existing JSON manifest. The recent list drops deleted projects and retains unavailable volumes.
- Manage changes through the editor’s version control panel and provider API. Git supports local status, history, diffs, staging and merge conflict review.
- Add multi-selection, alignment, distribution, snapping guides, and group undo to the canvas designer. Route keyboard focus and scrolling in Game view.
- Add fixed-tick animated tiles, parallax, transparent picking and continuous projectile collisions. Add scene-aware camera obstacles, actor framing and orbit transitions.
- Use [Wang 1.0.10](https://github.com/neko233-com/wang-mig/releases/tag/v1.0.10) with `const`, `var` and PascalCase annotations. Pin [wang-gui v0.7.0](https://github.com/neko233-com/wang-gui/releases/tag/v0.7.0) across the editor, examples and optional packages. The updater checks stable tags and their exact commits before replacing the lock.
- Add an Apple Silicon DMG, offline installation scripts and Windows x64 project open actions. Native Windows packaging remains a separate build.

## 0.4.13

- Upgrade the editor, build tools and all runtime modules to [Wang 1.0.9](https://github.com/neko233-com/wang-mig/releases/tag/v1.0.9). macOS requires Apple Silicon. Windows x64 continues to ship as ZIP and MSI.
- Load Spine JSON, SKEL and ATLAS through the independently tested [BlackEngine-Spine2D library](https://github.com/neko233-com/BlackEngine-Spine2D/tree/7fdec326cac04b724987e904cd1ebeb1e6b2102d). Full includes its verified sources and license for offline project imports. The test models and the 2D demo remain outside the release.
- On Mac, reuse GPU geometry while the mesh layout is stable. Update the pose, tint and deformation data each frame. Clipped meshes and unsupported weight counts use CPU rendering at the same tick.
- Run `be spine select PROJECT NAME` to upgrade untouched 0.4.11 or 0.4.12 modules. The importer keeps a backup and refuses to overwrite edited files. [Usage and compatibility](https://github.com/neko233-com/BlackEngine/blob/v0.4.13/docs/Spine.md)
- Preserve the normal update path when release metadata is unavailable by checking the official checksum list. Omit Apple filesystem metadata from exported project archives.

## 0.4.12

- Add independent debug, info, warn and error controls, platform logging and optional DebugConsole. Download example projects on demand using HTTPS or Git.
- Include the new engine ownership fixes, controller and rendering updates, and the offline Spine2D example in the source release.

- Build the desktop distribution and run focused tests through `tools/be.wang`. Verify the extracted ZIP, paired VM and native test counts, and isolated Download Center behavior.
- Run Windows and Linux update checks and a local CDN transfer test through the Wang Kiri driver. Export WeChat and Douyin projects using the Web SDK and the existing Node packager.

- Remove the PowerShell launcher, compiler payloads and desktop Embed libraries from Full. Download Center installs verified Wang compiler and Web SDK assets by platform. Windows Embed is optional on Windows x64.

- Run Spine JSON and SKEL characters directly in Wang. Importing assets, playing the game and exporting a Mac presenter require neither an official runtime download nor JavaScriptCore. The optional Mac comparison tests use pinned reference libraries outside the game.
- Solve IK, transform, path, slider and physics constraints in authored order. Sample springs at their authored rate with a fixed 60 Hz game clock. Mix and queue animation tracks, drive targets, process events and render clipped meshes and sequences.
- Compare 334 playback cases over 40,955 frames and check 2,289,126 indexed draw vertices against the independent Mac reference. [Reproduction, compatibility and limits](https://github.com/neko233-com/BlackEngine/blob/v0.4.12/docs/Spine.md)
- Select an existing model again to migrate unmodified 0.4.11 Wang modules. The source migration tool saves the old generated library under the project's build directory. Changed project code stays untouched.

## 0.4.11

- Import Spine JSON, SKEL or ATLAS with the matching PNG pages. Load characters from Wang game code, switch animations, layer costumes, change expressions and drive lips from PCM16 audio or an explicit value.
- On Apple Silicon, add `--runtime official` to `be spine import PROJECT FILE` to use the matching, verified Spine 4.1, 4.2 or 4.3 runtime. The runtime is downloaded on demand. [Spine terms](https://esotericsoftware.com/spine-runtimes-license) apply. No official runtimes or sample models are bundled. Portable mode retains its earlier feature limits.
- Simulate physics at 60 Hz, move IK targets, override constraint parameters, queue and mix tracks, read events and render clipped meshes with two-color tint. Mac tests compared 3,516 world-transform values against direct official API calls. [Setup and scope](https://github.com/neko233-com/BlackEngine/blob/v0.4.11/docs/Spine.md)
- Use `be spine arena PROJECT` for a single lower-left presenter or switch with Live2D in the mixed arena. Improve framing for animated rigs.
- Include Win32 resource-ownership fixes and the Tween changes below. Runtime and GPU verification for Spine was on Mac only.
- Tween now defaults to standalone scalar, vector and sequence clocks. Explicit pools return opaque UIDs instead of reusable indices. Pass the complete UID to all operations. See [migration and cancellation](docs/tween.md) for the generation and ownership rules.
- Fix finite ping-pong termination, oversized steps, delayed instant transitions, stale events and callback reentrancy. Add a [native Tick preview](docs/tween-preview.md) with headless JSON and PNG output.

## 0.4.10

- Run `be live2d arena PROJECT` on Apple Silicon. Switch one lower-left presenter between Live2D and a custom Spine 4.3 rig with V. Try four shaders, particle trails, impacts and three projectile types. Use `--verify` for deterministic screenshots or `--benchmark` for GPU timing.
- Spawn and control multiple Live2D GameObjects in mobile games. Android Vulkan and iOS Metal draw directly inside the scene pass. Use sprite insertion points in 2D, camera transforms and mesh occlusion in 3D. [Wang examples](https://github.com/neko233-com/BlackEngine/blob/v0.4.10/packages/BlackEngine-Live2D/README.md)
- Anchor a VTuber presenter to the lower left of the UI. Drive mouth opening and expressions from Wang, normalized voice levels or PCM16 audio.
- Reuse frame buffers and model textures, and interpolate between completed game states for smoother presentation. Physics still advances in fixed 1/60 second steps. Live2D remains off by default.
- Export Web, APK, AAB and Xcode projects directly from the Wang CLI or Build Support without PowerShell. Download Center installs separate Web, Android, iOS and Live2D components. Android outputs use development signing. Xcode handles Apple signing.
- Compile particle emitters, post-processing volumes and Live2D controllers from project settings. The desktop player renders these effects before DebugConsole.

- Use the native Wang CLI for new projects, HTTPS demo templates, checks and standard desktop builds. The editor prepares Wang in the background.
- Manage separate tools and mobile components from Download Center or `be download`. Independent downloads run concurrently. Reinstall verifies the new files before replacing the previous version. Removal is limited to BE-managed installations.

## 0.4.9

- Desktop releases use a single Full package. The editor includes wang-gui and one copy of each font. Fetch the compiler on demand and initialize demos from Git or HTTPS.
- Open File → Platform Build Settings → Build Support to check dependencies, install Android or iOS support and build a gameplay project. The CLI equivalents are `be platform` and `be player`. Mobile runtimes ship as separate, versioned archives.
- Control a Live2D model from the Wang session in Android and iOS games. Load the selected model, play motions, mix expressions and change parameters, position, scale, rotation and opacity. See the [game example](https://github.com/neko233-com/BlackEngine/blob/v0.4.9/packages/BlackEngine-Live2D/README.md).
- Render through an optional native OpenGL ES 3 overlay on the Vulkan and Metal players. The package is off by default. Enabled builds use the verified open-source Purism Core evaluator and work offline.
- Simulate physics3 chains at 60 Hz in mobile games and desktop preview. The solver supports weighted parameter inputs, gravity, wind, particle constraints and angular output. One model per session is supported. Advanced offscreen compositing remains unsupported.

## 0.4.8

- Enable Live2D per project with `be package enable PROJECT live2d --model assets/hero/hero.model3.json`. It is disabled by default. The first opt-in downloads and verifies the MIT-licensed Purism Core 1.1.0 evaluator. No proprietary Cubism Core is included or required.
- Preview models in a native desktop window, render transparent PNGs, or export a standalone desktop player. The Wang/OpenGL renderer supports parameter overrides, motion and expression sampling, drawable ordering, masks and compatible blend modes. Use the optional WebGL2 module in Web builds.
- Verified native rendering on Apple Silicon and WebGL2 in Chrome with a CC0 model. Advanced offscreen effects, physics and automatic embedding in other native rendering backends are not supported. See [Live2D usage](https://github.com/neko233-com/BlackEngine/blob/v0.4.8/packages/BlackEngine-Live2D/README.md).

## 0.4.7

- Browse local art with `be art list` and import individual paths or stable IDs with repeated `--select` arguments. Selections follow supported dependencies and preserve other entries in the same library.
- Read supported Unreal editor packages offline. Import static meshes, single-section skeletal meshes, reference skeletons, editable animation tracks, material parameters and level components. Bind matching animation tracks to skinned GLB models with `be art animate`.
- Import text Unity Prefabs and Godot scenes, including nested resources. Generate new BlackEngine scenes with `be art scene` and load verified documents from Wang. These tools run without the source editors. Cooked and virtualized payloads, proprietary compression, custom scripts and arbitrary shader graphs remain outside this import path.

## 0.4.6

- Edit Markdown, HTML, CSS, JavaScript and TypeScript in code with syntax highlighting and language-specific editing. Opening a document never runs its scripts.
- Use + to add local or Git targets and − to park them for later recovery. Search by name or ID and open a provider directly in code. Each target uses a typed BuildConfig. HarmonyOS is selectable for configuration export. HAP generation requires a project provider.

- Upgraded the Editor, desktop tools, Player SDKs and WeChat runtime together to [Wang 1.0.7](https://github.com/neko233-com/wang-mig/releases/tag/v1.0.7). One release record pins the source revision, host binaries, ABI headers and published SDKs.
- Wired authenticated Timeline, Director, camera, post-processing, fade and caption updates into the Windows D3D12 Player. The Linux and Windows Kiri checks run headlessly and cache one result per target. They do not exercise display hardware or install the MSI.
- Added a detached Project Git window and `be git` commands for status, staging, commit, fetch, merge, and push. The three-column conflict review supports editable text and per-block selection, compatible Excel cell merges, image previews, audio waveforms, and binary side selection.
- Pin wang-gui v0.6.0 for the Editor and the macOS Metal Player. Present desktop frames on display-driven deadlines, keep the simulation tick independent, and resize Metal targets with the client viewport.
- Connect the macOS and iOS presentation channels to their native Player sources and add the optional protected code feed to the macOS and Linux gameplay owners. Release acceptance remains separate for each platform.
- Added project- and channel-bound signing for post, Timeline, and Director updates, with macOS and iOS host verification. Added a dynamic Metal grading pass, Demo3D checkpoints, and signed Demo3D WBC handoff coverage on macOS arm64. The iOS Store Player accepts signed presentation resources only.
- Added Refresh Assets to the Cinematic Timeline panel and atomic in-process updates for Timeline, Director, post-processing profiles, and project-defined data. Compatible edits preserve playback state. Local WBC watcher coverage now verifies gameplay field migration.
- Added a deterministic cinematic director with gameplay signals, fact-driven branches, cue delivery, and live actor camera bindings. Rehearse branches in the stopped Editor or run `be cinematic story` without scene assets.
- Added a stopped Cinematic Timeline preview, three opt-in directing lessons, and camera-table conversion for Unity and Unreal coordinate conventions.
- Added the Simple Cloud Server client and `be cloud verify` for versioned KV and room synchronization over JSON, ByteMsg233, or Protobuf v3.
- Added a separate Live Preview Manager window for stopped Editor sessions. Pause Spine, FBX, particles, combat effects, and Canvas independently while retaining manual timeline control.
- Added static post-processing presets with revision-checked saving on macOS and Windows. The stopped material and model preview also accepts timed monochrome, black, and white flash components.
- Added saved Build Profiles, JSON-driven Diagram Design with SVG export, and a revision-checked asset GUID refactor workflow.
- Windows GPU projects require Direct3D 12. The standalone Windows Player host uses Wang Embed ABI 2. Windows-target 2D and 3D bytecode calls passed on Apple Silicon. Source reload, embedded Editor Play, Duo, and particles remain outside the migrated Windows path.
- Added the macOS arm64 Metal Player build route. An arm64 probe rendered a 21,678-triangle BE2 scene from a WBC gameplay frame. The Metal scene API is supplied by wang-gui v0.6.0.
- Added an untextured Vulkan 3D Player route for Linux x64 with X11 or XWayland. Its WBC and geometry passed headless checks. The Kiri Linux check runs without a window.
- The Android player uses native OpenGL ES 3 and Wang Embed. The Editor and CLI share a managed build toolchain and support APK and AAB exports. Local verification uses BlueStacks on macOS and MuMu or BlueStacks on Windows.
- Added a desktop release check for the Windows ZIP and MSI and the macOS arm64 ZIP. The publisher verifies a combined SHA-256 list and checks drafts against all uploaded asset hashes before publishing.
- Verified an arm64 Android Demo3D on BlueStacks Air with OpenGL ES 3.2 and a 120-frame render log. Headless checks verified APK signing, both native ABIs, 16 KiB ELF alignment, AAB signing and rejection of modified bundle content.
- Enabled native Android particles through the shared WBC runtime. An enabled Demo2D APK ran for 120 frames on BlueStacks Air. A separate no-window ABI check verified 48 particle instances and the state hash.
- iOS Metal source exports carry matching arm64 Wang Embed archives for the device and simulator. The exported project built an arm64 simulator app and an unsigned arm64 device IPA, both targeting iOS 16.0.

- Enabled typed project callbacks with `--editor-entry`. Extension registration, Inspector, preview, commands and reload passed on the published compiler.
- The Component menu opens a script example in code.
- Added compact dark controls, folder-first natural sorting and hierarchy details. The red Material removal button sits to the left of its drag handle and supports undo.
- Updated the Windows Embed header and verified compiler selection for desktop packages.

## 0.4.5

- Build project tools in Wang with hot reload, annotation-driven Inspector fields, method buttons, conditional controls and project settings. Opening a project does not execute its scripts.
- Keep per-object edits across schema changes, detect save conflicts, and jump from compiler errors to the independent code window.
- Add a customizable Inspector preview, play-bar tools and session time scale, searchable project preferences, project icons and guided tours.
- Edit all three local rotation axes, link scale values, and record Scene, Game or the full editor window.
- Strip editor-only code and metadata from player output. Shared game sources should use `@Editor.*` or `@EditorOnly`. Existing extension entry points with a manual `main()` continue to work.
- Include the Windows x64 platform module and a verified Wang Embed ABI 2 static library in the Full package. Run the editor smoke check directly against the installed application.
- Read [the extension guide](https://github.com/neko233-com/BlackEngine/blob/v0.4.5/editor/docs/desktop-review.md) for setup and migration.

## 0.4.4

### Project Studio, images and playback

- Added Pixel, Aseprite, Tiled, Atlas, Terrain, Audio and VFX to the project Assets menu. Agents can inspect, preview and apply the same recipes with revision checks. Square pixel recipes can update the SVG application icon.
- Added static WebP, JPEG, BMP, TGA and GIF import alongside PNG. GIF supports timed frame composition, seeking, looping and sheet export. Aseprite editing exports a flattened frame to a new file.
- Added custom cursor hotspots and restore, Web MP4 controls, HTTP byte-range delivery, native macOS AVKit playback and explicit Windows Media Foundation network sources.
- Web and mini-game sessions reuse the current sprite batch and omit renderer dependencies from the Wang frame program. Web 3D gains multisample antialiasing and density-aware resizing. Desktop builds use two bounded workers. Windows ZIP and MSI share one verified payload.

### Engine and editor

- Hardened pointer, gesture, scroll-view, virtual-list, and world-input state transitions; invalid finite extremes no longer overflow gesture calculations.
- Extended Agent scene edits for camera, hierarchy visibility, and GLB mesh indices with batch-safe validation.
- Improved the focused test runner for case-insensitive selectors and its reviewed editor/font inputs.

### Samples

- Added ChronoArena parry timing cases and HandCanvas focus, inspection, TIDE gaze, and Dragon jaw behavior.
- Added resumable strategy-grid order checkpoints with VM/native replay coverage.

### Web and Android

- Added a project position HUD to Web gameplay and an offline Android WebView APK route. Android native/AAB packaging is retired; the WebView route requires the local Android SDK and uses a local development signing key.

### Desktop release tooling

- Added a Windows x64 public release pack that emits both ZIP and MSI with one combined SHA-256 manifest. The developer ZIP-only command remains available.
- The public desktop artifact is the macOS arm64 Full ZIP. The Windows x64 ZIP and MSI require a separate native build.

### Verification

- Current Wang Release: `1.0.0`, SHA-256 `d8dd0df14d205468fded42c097b7e388391a61aa432cdbd3f2ca083009ae4a75`.
- 37 affected engine test files: 261 interpreter and 261 native cases; editor AgentEdit: 11/11 per backend; ChronoArena, HandCanvas, and strategy-grid: 58/58 per backend.
- Web gameplay ABI, model-import Node tests (40/40), focused-test staging, self-update, and CI static checks (227/227) passed.
- macOS arm64 checks cover Studio, Agent commands, native cursor creation, local and loopback HTTP MP4, the offline Android WebView APK build, and 78 Web and mini-game cases. Chrome rendered 1920×1080 at 60 FPS in a short Demo2D run on an Apple M4. This measurement applies to that scene and host.
- The native Android toolchain migration test expects the WebView route to be retired and still fails. Windows native packaging, iOS device playback, Android device playback, Linux and WeChat DevTools are unverified.
