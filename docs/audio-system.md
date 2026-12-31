# BlackEngine audio system (`packages/blackengine-audio-runtime/src/AudioSystem.wang`)

Deterministic, fixed-point PCM mixer layered on `packages/blackengine-audio-runtime/src/Mixer.wang`.
Public API is PascalCase. Mutable state lives only in an `AudioSystem` instance:
**zero mutable globals**. Module-level `const` bindings are immutable constants.

Status labels follow `docs/interface-lock.md`.

## What is implemented `[implemented]`

- `AudioClip`: id, sample rate, owned int16-range PCM sample list.
- `AudioSource`: clip reference, loop flag, volume, pitch, pan, Q16 playback
  position, bus, optional 3D position. Voice slots come from the mixer pool.
- `AudioListener`: position + forward/up orientation. Minimal 3D pan model:
  right = up x forward; pan = dot(normalize(source - listener), right).
- Deterministic DSP: integer / fixed-point only. No float in the mix path.
- Output: interleaved stereo little-endian 16-bit byte stream (preallocated
  list, cleared and refilled per mix) plus counters.
- Platform capability table for windows / linux / android / ios / web.
- Rejection of invalid clip / bus / voice ids with explicit code + message.
- Uncompressed WAV PCM decode (8/16/24/32-bit, mono/stereo) into Q15 clips,
  see [audio-wav.md](audio-wav.md). Device capture/playback and compressed
  codecs are still out of scope.

## Fixed-point conventions

| Quantity | Format | Full scale |
|---|---|---|
| PCM sample | int64 holding int16 range | `32767` / `-32768` |
| Gain, volume, bus gain, pan | Q15 | `PCM_ONE = 32768` |
| Pitch step, playback position | Q16 | `POS_ONE = 65536` (1.0) |

Mix per source per frame:

```
pos      = source.position (Q16)
idx      = pos / POS_ONE                     // nearest-neighbour resample
sample   = clip.pcm[idx]
pan_l    = 1.0 - max(pan, 0)                 // Q15
pan_r    = 1.0 + min(pan, 0)                 // Q15
gain     = bus_gain * volume                 // Q15
acc_l   += sample * pan_l * gain / (PCM_ONE * PCM_ONE)
acc_r   += sample * pan_r * gain / (PCM_ONE * PCM_ONE)
```

Accumulators clamp to `[-32768, 32767]`; bytes are emitted as
`[L_lo, L_hi, R_lo, R_hi]` (two's complement, little-endian).
Looping wraps `pos %= clip_frames * POS_ONE`; a non-looping source is stopped
when its playback position reaches the end. No wall clock, no random source.

## Public API

```wang
pub fn AudioNew(capacity: int64, max_frames: int64) -> AudioSystem
pub fn AudioLoadClip(s: AudioSystem, id: int64, sample_rate: int64, pcm: List<int64>) -> int64
pub fn AudioPlay(s: AudioSystem, clip_id: int64, bus: int64, looping: bool) -> int64
pub fn AudioStop(s: AudioSystem, id: int64) -> bool
pub fn AudioSetListener(s: AudioSystem, x: int64, y: int64, z: int64,
                        fx: int64, fy: int64, fz: int64,
                        ux: int64, uy: int64, uz: int64)
pub fn AudioMix(s: AudioSystem, frames: int64) -> List<int64>
pub fn AudioStats(s: AudioSystem) -> string
pub fn AudioCapability(platform: string) -> string
```

Supporting PascalCase API: `AudioSourceSetVolume`, `AudioSourceSetPitch`,
`AudioSourceSetPan`, `AudioSourceSetSpatial`, `AudioSourceSetPosition`,
`AudioSetBusGain`, `AudioPlatforms`, `AudioCapabilityRecord`, `AudioBytes`,
`AudioLastCode`, `AudioLastError`, `AudioClamped`, `AudioClipSampleRate`,
`AudioClipLength`, `AudioClipSample`, `AudioSourceIsStopped`,
`AudioSourcePosition`, `AudioSourceEffectivePan`, `AudioMixCalls`,
`AudioSamplesMixed`, `AudioBytesWritten`, `AudioCapacity`, `AudioClipCount`,
`AudioPlayed`, `AudioStopped`, constant getters (`AudioPcmOne`, `AudioPcmMin`,
`AudioPcmMax`, `AudioPosOne`) and error-code getters.

WAV file wiring lives in `Wav.wang`: `WavDecode(bytes)`, `WavDecodeFile(path,
max_bytes)`, `WavLoadClip(s, path, id, max_bytes)` — details in
[audio-wav.md](audio-wav.md).

`AudioNew` preallocates the source table, bus gains and a byte buffer of
`max_frames * 4` bytes. `AudioMix` never grows them; `frames > max_frames` is
clamped and reported through `AudioLastCode`. `AudioLoadClip` copies PCM, so
caller mutations cannot change a loaded clip.

## Platform capability table

| Platform | Backend | Status | Note |
|---|---|---|---|
| windows | WASAPI | `[planned]` | PCM fixed-point mix only; device output and mp3/ogg decode not implemented |
| linux | PulseAudio/ALSA | `[planned]` | same |
| android | AAudio | `[planned]` | same |
| ios | AudioUnit | `[planned]` | same |
| web | WebAudio | `[blocked]` | no wasm AudioContext bridge; PCM fixed-point mix only; mp3/ogg decode not implemented |
| anything else | none | `[blocked]` | no entry in audio capability table |

Backend names are a model only — no backend is opened, no device is queried.
Offline WAV PCM decoding lives in `Wav.wang` ([audio-wav.md](audio-wav.md));
the table above describes device backends, none of which is opened here.

## Honest boundaries

- Real audio device output: `[planned]` everywhere; not implemented, not verified.
- mp3 / ogg / FLAC / AAC / any compressed decode: `[planned]`; not implemented.
  Uncompressed WAV PCM is decoded by `Wav.wang` (see [audio-wav.md](audio-wav.md));
  everything else must arrive as caller-supplied Q15 PCM fragments.
- Platform audio APIs (WASAPI / PulseAudio / ALSA / AAudio / AudioUnit /
  WebAudio): `[planned]` or `[blocked]` as tabled above; no FFI, no SDK, no
  wasm bridge in this build.
- 3D model is deliberately minimal: pan from the right-vector dot product, no
  distance attenuation, no HRTF, no reverb, no doppler.
- Pitch uses nearest-neighbour resampling without interpolation or anti-aliasing.
- AudioSystem does not chase mixer fades; fades stay a Mixer.wang concern and
  are exposed through the mixer object owned by the system.

## Verification (this lane, single file only)

```powershell
. ./tools/wang.ps1
$w = Get-Wang
& $w test packages\blackengine-audio-runtime\tests\AudioSystem.test.wang          # interpreter
& $w test packages\blackengine-audio-runtime\tests\AudioSystem.test.wang --native # native AOT
```

Test coverage: single/multi source addition, pan routing, pitch (2.0 and 0.5),
loop wrap, positive and negative clamp, bus gain, 3D listener pan, two-run byte
identity, platform matrix, invalid id / duplicate clip / full-pool rejection.

WAV decoder coverage: `tests/AudioWav.test.wang` 11/11 on the VM and native
AOT (16/24/32/8-bit mono and stereo decode, exact Q15 values, interleaving
order, explicit rejection of bad magic / truncation / float tag / bad depth,
file round trip, double-run byte identity).

This lane did not run the full `be test` suite and did not touch
`docs/interface-lock.md` (read-only for this lane); integrator should add the
`packages/blackengine-audio-runtime/src/AudioSystem.wang` entry to the frozen API section.
## Independently nameable audio runtime

The canonical source owner is now `packages/blackengine-audio-runtime` (Wang 1.0.11; BlackEngine >=0.5.0). The package entry `AudioRuntime.wang` exposes direct clip creation, Q15 and explicit decoded-Q31 load/replace, play/stop/mix, clip length/rate, source stop state, last code and policy getters. The stock Mixer, AudioSystem and ClipIngress files retain their exact bytes, with no duplicate owner or compatibility shim. The package does not export all low-level mixer operations through its entry. The clip sample rate is still metadata; no implicit resampling, host clock or device.

Private moved-graph qualification on the official Apple ARM64 Wang 1.0.11 compiler: local named dependency marker 1/1 each Source/WBC/native; 81 existing core/duplex/safe tests pass Source/native and 78 pass WBC; the 3 WinmmPlan WBC cases remain unexecuted with the same pre-existing E_WBC_INCOMPLETE diagnostic. The immutable WangAudio rate experiment passed its 3 cases each Source/WBC/native with the unchanged lock. Existing business and developer-tool graphs (7 roots) were checked, not run, before and after the path-only move; all seven retained identical E_MODULE_ALIAS_CASE/E_LEGACY_MODULE_NAME code/message multisets. Those graphs are **not runtime-qualified**; no legacy compatibility layer or unrelated source alias migration is included. Actual private receipt `b08a0ab0ef94d3ca71a50d46e9a19e1ae3fd5553a579b99b9ffb698abe70a56c`. No physical device, realtime performance, general hardware or full Engine release claim.
