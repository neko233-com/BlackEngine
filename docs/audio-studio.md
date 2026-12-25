# AudioStudio — editor-only deterministic PCM authoring

AudioStudio is a built-in audio authoring tool in the AI/creation group. It
synthesizes PCM16 mono WAV sound effects from deterministic integer DSP, with
no wall clock, no external RNG, and no top-level mutable globals.

## Files

| Path | Role |
|---|---|
| `src/editor/AudioStudio.wang` | Pure Wang synthesis, mix, fade, peaks, WAV encoder, hash, 24 built-in recipes, catalog schema/hash validation |
| `src/tools/AudioStudioTool.wang` | Pure Wang CLI: `catalog`, `bake`, `synth`, `validate`, `peaks` |
| `tools/audio-studio.ps1` | pwsh 7 wrapper using `Get-Wang` / `Invoke-BeBuildBin`, enforces runtime `assets/` boundary |
| `tools/test-audio-studio.ps1` | Strict ownership, VM + native tests, CLI bake/list/synth/validate/peaks gate, RIFF + non-silent + determinism + refusal |
| `tests/AudioStudio.test.wang` | 10 `@Test` functions (VM + `--native`) |
| `editor/audio-assets/` | Generated editor-only built-in assets: `catalog.json`, 24 `*.wav`, `README.md` |

## Synthesis API (`src/editor/AudioStudio.wang`)

- `AudioClip { name, sample_rate, channels, samples: List<int64>, error }` —
  int16 samples stored as int64 in `-32768..32767`; `sample_rate` is `22050` or
  `44100`; mono (`channels = 1`).
- `Synth(kind, duration_ms, seed, sample_rate) -> AudioClip` — 12 kinds:
  `hit`, `coin`, `explode`, `laser`, `chime`, `whoosh`, `pop`, `damage`,
  `levelup`, `footstep`, `ui_click`, `ambient_hum`. Sample value is a pure
  function of `(kind, sample index, seed, sample rate)`.
- `ApplyGain(clip, gain)` / `Mix(a, b, gain_a, gain_b)` — Q16 gains
  (`65536` = unity, range `0..131072`), clamped to int16.
- `Fade(clip, fade_in_ms, fade_out_ms)` — linear Q16 in/out ramps, clamped.
- `Peaks(clip, buckets)` — `List<int64>` of `0..255` envelope values.
- `WavEncode(clip)` — `List<int64>` bytes of RIFF/WAVE PCM16 mono (44-byte
  header + little-endian samples).
- `Hash(clip)` — deterministic content hash (name, rate, channels, samples).
- `BuiltinRecipes()` / `ClipFromRecipe(r)` / `CatalogJson()` /
  `ValidateCatalogText(text)` — 24 recipes (12 kinds × `light`/`deep`), each
  with tags, duration, seed, gain, fades, sample count, byte size and hash.
  Catalog format is `blackengine.audio-studio/1`.

## Commands

```powershell
pwsh -NoProfile -File ./tools/audio-studio.ps1 list
pwsh -NoProfile -File ./tools/audio-studio.ps1 bake
pwsh -NoProfile -File ./tools/audio-studio.ps1 validate
pwsh -NoProfile -File ./tools/audio-studio.ps1 synth -Kind chime -DurationMs 300 -Seed 4242 -Out build/chime.wav
pwsh -NoProfile -File ./tools/audio-studio.ps1 peaks -Kind explode -DurationMs 300 -Seed 55 -Buckets 32
pwsh -NoProfile -File ./tools/test-audio-studio.ps1
```

Direct CLI entry (built via `Invoke-BeBuildBin` into `build/audio-studio`):

```powershell
../wang/target/release/wang run src/tools/AudioStudioTool.wang -- catalog
../wang/target/release/wang run src/tools/AudioStudioTool.wang -- bake editor/audio-assets
../wang/target/release/wang run src/tools/AudioStudioTool.wang -- validate editor/audio-assets/catalog.json
../wang/target/release/wang run src/tools/AudioStudioTool.wang -- synth hit 160 1234 build/hit.wav
../wang/target/release/wang run src/tools/AudioStudioTool.wang -- peaks chime 300 4242 32
```

`validate` checks catalog schema (`format`, `editor_only`, `count`, required
fields, tags, file naming, sizes), recomputes every clip hash from its recipe,
and compares every WAV byte-for-byte with the expected RIFF/WAVE payload.

## Editor-only packaging boundary

`editor/audio-assets/**` is Editor-only authoring content. These WAVs and
`catalog.json` are **never** copied into runtime player builds, templates,
bundles, or published game packages. Both `tools/audio-studio.ps1` and
`src/tools/AudioStudioTool.wang` refuse any output path containing a path
segment `assets`, and the catalog carries `"editor_only": true` and
`"packaging": "editor-only-never-runtime"`. Changing synthesis code requires
rebaking the catalog and all WAVs together; `validate` rejects stale hashes.

## Verified evidence (macOS host, `../wang/target/release/wang` 1.0.0)

| Command | Result |
|---|---|
| `../wang/target/release/wang check src/editor/AudioStudio.wang --ownership` | `ok: 1 module(s), 21 function(s), 2 struct(s)`; `ownership: ok` |
| `../wang/target/release/wang check src/tools/AudioStudioTool.wang --ownership` | `ok: 4 module(s), 109 function(s), 9 struct(s)`; `ownership: ok` |
| `../wang/target/release/wang check tests/AudioStudio.test.wang --ownership` | `ok: 2 module(s), 32 function(s), 2 struct(s)`; `ownership: ok` |
| `../wang/target/release/wang test tests/AudioStudio.test.wang -j 1` | `result: 10 passed, 0 skipped, 0 failed, 10 total` |
| `../wang/target/release/wang test tests/AudioStudio.test.wang -j 1 --native` | `native: 10 passed, 0 failed, 0 unsupported, 1 file(s)` |
| `pwsh -NoProfile -File ./tools/audio-studio.ps1 bake` | `{"action":"bake","bytes":394676,"clips":24,"ok":true,...}` |
| `pwsh -NoProfile -File ./tools/audio-studio.ps1 validate` | `{"action":"validate","bytes":394676,"clips":24,"ok":true}` |
| `pwsh -NoProfile -File ./tools/test-audio-studio.ps1` | `ok:true, ownership:3, interpreter:10, native:10, recipes:24, wavs:24, bakedBytes:394676, bakeDigest:7f317a4162476406f643bcb7916501fa7c892a40351eb5bdef86323b381332b8, synthHash:716794389, synthSha256:4d7f70500285788e89774bf0863a2146ce3cd97338eab7cbed3a091c8852dd9a, peaksBuckets:32, validateBuiltIn:24, assetsRefusal:true` |

Windows and Linux hosts: 未验证 (no cross-platform claim beyond macOS native
AOT + VM execution on this host).
