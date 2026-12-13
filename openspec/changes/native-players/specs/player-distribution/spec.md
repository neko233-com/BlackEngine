## ADDED Requirements

### Requirement: Native players

BlackEngine SHALL compile the shared Wang scene into machine code for Windows, Android and iOS and SHALL NOT use WebView, browser bundles or a VM fallback for those targets.

#### Scenario: Installed binaries

- **WHEN** a Windows MSI or Android APK is installed on this PC or MuMu
- **THEN** the installed entry displays the Wang scene and verification records the artifact hash, process and rendered frame

#### Scenario: Standalone native Vulkan regression

- **WHEN** a Windows x64 development host runs the full offscreen pipeline on the reference player scene
- **THEN** the native probe must require a real Vulkan device and all enabled passes, produce a fresh nonblank PNG matching the interpreter pixel for pixel, and fail instead of skipping if the device is unavailable. This does not change the installed player's WGL backend.

#### Scenario: Camera-correct Vulkan probe

- **WHEN** the scene camera moves away from the origin or a mesh has nonzero depth
- **THEN** Vulkan and the coverage reference must project world XYZ using the camera basis, perspective, viewport aspect and near/far range. Matrix uploads must fit the 64-byte uniform buffer.

#### Scenario: iOS requires Apple tooling

- **WHEN** an iOS archive is requested without Xcode or signing
- **THEN** the build fails explicitly; exporting sources is not counted as an archive

#### Scenario: Apple archive evidence

- **WHEN** a Mac completes a signed release archive
- **THEN** verify the device architecture, signature, expected team, compiled Metal shader library, bundled asset bytes and absence of web content before export. Record a local JSON report distinct from device execution evidence.

### Requirement: Web player

The HTML player SHALL submit actual geometry to WebGPU and report unsupported devices explicitly.

#### Scenario: Missing GPU

- **WHEN** no compatible adapter exists
- **THEN** the player reports the issue instead of silently presenting a software image

### Requirement: Signed resource delivery

Players SHALL accept only authenticated data updates and retain the last accepted resource on network, version, integrity or signature failure.

#### Scenario: Color asset

- **WHEN** the host verifies an increasing BE1 manifest signed with pinned P-256 and a matching 3-byte SHA-256 addressed RGB resource
- **THEN** the host persists it atomically and supplies the color to the scene without reinstalling the player

#### Scenario: Bad release

- **WHEN** an old, malformed, truncated or tampered release arrives
- **THEN** no unverified color becomes active and offline play remains available

### Requirement: Editable scenes and live geometry

The builder SHALL validate be.scene/1 data, use stable node identifiers rather than display names or source order for animation, and cook bounded little-endian BE2 geometry as defined by docs/interface-lock.md.

#### Scenario: Local authoring

- **WHEN** the author saves an invalid node or an incomplete edit during preview
- **THEN** the previous scene remains active and a later valid save can replace it without restarting the player

#### Scenario: Signed geometry replacement

- **WHEN** an authenticated, increasing BE2 version passes size, hash, finite-value and layout checks
- **THEN** the player replaces geometry, camera and lighting without resetting the independent BE1 override. Scenes with behavior follow the player-behavior migration contract; otherwise retain elapsed presentation time

#### Scenario: Invalid geometry

- **WHEN** the payload has a partial triangle, a nonfinite value or more than 65536 triangles (65533 when the optional 99-float behavior block is present)
- **THEN** the player rejects the payload without overwriting the accepted scene

### Requirement: Performance evidence

Release evidence SHALL distinguish GPU submissions from displayed frames and include platform, adapter, resolution, workload, measurement interval and test mode.

#### Scenario: Local performance smoke

- **WHEN** a hidden probe, browser submission test or emulator run completes
- **THEN** its results are recorded with those limitations and cannot substitute for release-device frame timing

### Requirement: Texture delivery and GPU residency

Players SHALL accept a signed BE3 albedo detail texture independently of BE1 tint and BE2 geometry when the scene requires at most layer 1. Scenes requiring higher layers MUST update via BE4 only. The independent index is texture.txt and the SHA-256 addressed payload uses .betex.

#### Scenario: GPU layout

- **WHEN** decoding the texture
- **THEN** require ASCII BTX1 then unsigned 32-bit little-endian width and height for a single image, or BTX2 then little-endian uint16 width and height and uint32 depth (2..64) for an array. Each dimension is 1..2048. Require exactly width × height × depth × 4 bytes of RGBA8 unorm, layers in order and rows from top to bottom; max 16777228 bytes including header. RGB multiplies lit color using alpha as the strength (0 = unchanged). Sample only bound nodes (by default id 1 uses layer 1). Repeat at one tile per world unit, planar coordinates before animation, using position minus pivot, dominant absolute normal X → zy, Y → xz, Z → xy, X then Y tie priority. A white fallback leaves the base scene unchanged. Upload on change, not every frame.

#### Scenario: Valid online and offline swaps

- **WHEN** a validated newer signed texture is available during play
- **THEN** the GPU renders the replacement without resetting animation, scene or tint; the verified texture remains available on offline restart

#### Scenario: Invalid or misdirected texture

- **WHEN** a signed texture has wrong magic, zero or oversized dimensions, truncated or trailing pixels, a stale version, wrong channel or bad hash
- **THEN** the last accepted resource and its version remain active

#### Scenario: Embedded texture

- **WHEN** the builder receives a PNG or a readable palette asset with -Texture
- **THEN** the built application includes the cooked texture for first launch without an update server or editor install; a verified BE3 update takes priority over the bundled asset

### Requirement: Portable package manifest handling

Asset manifest and lock-file readers SHALL use the same Wang fs package for existence tests as for reads, without invoking git or requiring a VM fallback.

#### Scenario: Native package metadata

- **WHEN** a Windows native build loads a missing manifest or round-trips package metadata and its lock
- **THEN** it returns an empty default or the saved package, tag and commit respectively, as under the interpreter

### Requirement: Signed atomic bundle generations

Players SHALL support an explicit bundle mode, separate from independent BE1/2/3/5 polling, that resolves a signed root through asset dependencies to content-addressed chunks. No frame may mix two releases. A completed release must survive offline restart. Wire format and platform responsibilities are in design.md.

#### Scenario: Interrupted transfer

- **WHEN** a later chunk is missing, malformed, oversized or corrupt
- **THEN** preserve the active generation and verified earlier chunks; retry only absent or invalid chunks after restart, verifying stored bytes again

#### Scenario: Atomic change

- **WHEN** an eligible new root and every required chunk validate, and all required resources (including BE5 if present) can be prepared
- **THEN** swap tint, geometry and texture together without changing presentation time; persist one complete, re-verifiable generation for offline launch

#### Scenario: Staged rollback

- **WHEN** the bucket is outside rollout, or the version is old or conflicting
- **THEN** keep the installed generation; allow an earlier asset set when republished at a greater signed version

#### Scenario: Cache budget

- **WHEN** downloads span successive generations
- **THEN** bound staging and content-addressed chunk storage, retain the current generation and evict obsolete unreferenced chunks independently of active data

### Requirement: Native event audio and reloadable banks

Players SHALL support gesture-triggered PCM playback through platform audio APIs. Authoring accepts readable cue definitions and PCM WAV. A BAK1 bank can be embedded, delivered independently as BE5, or pinned as a dependency of a signed BE4 release. See design.md for layout.

#### Scenario: Live voices

- **WHEN** a valid bank replaces a playing clip
- **THEN** the old voice retains its samples until completion, and the next trigger resolves the new bank by stable cue ID without restarting the player

#### Scenario: Broken audio

- **WHEN** the bank has an invalid format, duplicate ID, bad frame count or partial samples
- **THEN** reject the bank, retain the previous audio and in bundle mode reject the entire new generation before publishing graphics

#### Scenario: First launch and suspension

- **WHEN** the user has not triggered playback or the player is suspended
- **THEN** do not autoplay, leave device and system volume untouched, and release or pause active audio resources on suspension

#### Scenario: Wang DSP stable ID replacement

- **WHEN** AudioReplaceClip replaces a loaded mono Q15 clip between mix calls
- **THEN** its slot count remains constant, existing voices pin the old PCM until stopped, and an unknown ID or invalid replacement leaves the registered PCM unchanged
