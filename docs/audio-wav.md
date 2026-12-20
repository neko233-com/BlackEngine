# WAV PCM decoder (`src/audio/Wav.wang`)

Pure Wang, offline RIFF/WAVE PCM loader. No float in the parse path, no
bitwise operators, no codec, no device I/O. Deterministic: identical input
bytes always produce the same Q15 sample list, on the VM and under native
AOT. This module only decodes uncompressed PCM; it does not play audio and
does not decode compressed containers.

Status labels follow `docs/interface-lock.md`.

## What is supported `[implemented]`

- RIFF/WAVE container: `RIFF` magic, `WAVE` form, `fmt ` and `data` chunks,
  odd chunk sizes padded to an even boundary; unknown chunks are skipped.
- Format tag 1 (PCM) only.
- Bit depths: 8-bit unsigned, 16-bit signed little-endian, 24-bit signed
  little-endian, 32-bit signed little-endian.
- Channel counts: mono (1), stereo (2), interleaved frame-major order.
- Sample rates 1 .. 384000 Hz.

## Q15 conversion

The engine PCM range is Q15 `[-32768, 32767]`. Each source sample is mapped
arithmetically and clamped to that range:

| Source format | Conversion to Q15 | Notes |
|---|---|---|
| 8-bit unsigned | `(b - 128) * 256` | center 128; range `[-32768, 32512]` |
| 16-bit signed LE | pass-through | two's complement, sign-extended from u16 |
| 24-bit signed LE | sign-extend, then `/ 256` | low 8 bits discarded; range `[-32768, 32767]` |
| 32-bit signed LE | sign-extend, then `/ 65536` | range `[-32768, 32767]` |

Signed scaling uses integer arithmetic division (truncation toward zero); the
clamp keeps the result inside int16 range regardless.

## Output

`WavResult` fields:

| Field | Meaning |
|---|---|
| `ok` | decode succeeded |
| `error` | explicit failure message, empty on success |
| `sample_rate` | Hz from the `fmt ` chunk |
| `channels` | 1 or 2 |
| `bits` | 8 / 16 / 24 / 32 |
| `frames` | `data_len / block_align` |
| `pcm` | interleaved Q15 samples, `pcm.Len() = frames * channels` |

## Public API

```wang
pub fn WavDecode(bytes: List<int64>) -> WavResult
pub fn WavDecodeFile(path: string, max_bytes: int64) -> WavResult
pub fn WavLoadClip(s: AudioSystem, path: string, id: int64, max_bytes: int64) -> int64
```

- `WavDecode` decodes a caller-owned byte list.
- `WavDecodeFile` reads the file through the sandboxed fs layer (bounded by
  `max_bytes`; `<= 0` falls back to 16 MiB), then calls `WavDecode`.
- `WavLoadClip` is the wiring entry: decode the file and register it through
  the existing `AudioLoadClip` signature. Returns the clip id on success,
  `-1` on failure. It does not change `AudioLoadClip`'s contract.

## Limits and rejection behavior

The decoder fails explicitly (no panic, no partial clip) on:

- shorter than the 12-byte RIFF header;
- non-`RIFF` magic or non-`WAVE` form;
- missing `fmt ` or `data` chunk;
- `fmt ` chunk shorter than 16 bytes;
- format tag other than 1 (WAVE_FORMAT_EXTENSIBLE 0xFFFE, IEEE float 3,
  ADPCM, μ-law, A-law, …);
- channel count other than 1 or 2;
- bit depth other than 8 / 16 / 24 / 32;
- sample rate outside `1 .. 384000`;
- empty `data` chunk, or data size not divisible by `block_align`;
- sample count over the internal cap `WAV_MAX_SAMPLES = 16777216`
  (16M samples ≈ 186 s stereo at 44.1 kHz);
- chunk declared size running past the end of the buffer;
- file missing, unreadable, or over the `max_bytes` file limit.

## Channel layout note

`pcm` keeps the source interleaving: frame 0 left, frame 0 right, frame 1
left, … The `AudioSystem` clip model holds one sample per frame, so splitting
a stereo clip into two mono voices, or downmixing to mono, is the host's
responsibility. This module does not resample; the clip's sample rate is the
file's native rate.

## Honest boundaries

- No mp3 / ogg / FLAC / AAC / any compressed decode: `[planned]`, not implemented.
- No WAVE_FORMAT_EXTENSIBLE decode (channel mask, sub-format GUID): `[planned]`.
- No real audio device capture or playback from this module; that remains a
  platform-backend concern in `AudioSystem.wang`.
- 24/32-bit scaling discards low bits by design; it is not dithered.
- No resampling, no sample-rate conversion between file and mixer.

## Verification

```powershell
$w = "C:\Users\14170\Desktop\Code\neko233-Projects\wang\target\release\wang.exe"
& $w test tests\AudioWav.test.wang --quiet          # VM
& $w test tests\AudioWav.test.wang --native --quiet # native AOT
```

Coverage (`tests/AudioWav.test.wang`, 11 cases, VM + native AOT both pass):
16-bit mono exact decode + mix; 8-bit unsigned center mapping; 24-bit stereo
interleaving; 32-bit mono scaling; 16-bit stereo non-silent mix; bad RIFF
magic rejected; truncated data chunk rejected; IEEE float format tag rejected;
unsupported bit depth rejected; double-run decode and mix byte-identical;
file round trip through `WavDecodeFile` / `WavLoadClip`, missing file rejected.
