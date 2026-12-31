# Explicit decoded clip rate bridge (developer experiment)

The stock engine mixer consumes one mono Q15 scalar per output frame at pitch 1; its clip sample rate is metadata. Treating 441 samples at 44.1kHz as 441 frames in a logical 48kHz output domain yields 9.1875ms instead of 10ms. This experiment explicitly projects decoded caller-owned Q31 input from 44100 or 48000 to 48000, then uses the existing `ClipLoadDecodedQ31` / `ClipReplaceDecodedQ31` stock clip owner. It does not alter default ingress, pitch policy or engine dependency graph.

`ClipLoadAtOutputRate` / `ClipReplaceAtOutputRate` take explicit source/output rates, channel count and the existing mono/left/right/mean policy, complete nonempty input bytes, and caller input/output frame caps (each 1..131072; input ≤1MiB). Before resampling, the checked floor output frames must fit the caller cap. The sole WangAudio `ResampleQ31Bandlimited` performs exact existing 48-tap Q30 44.1→48 profile or its identity copy; returned count, bytes, channels and rate are checked before delegating to the stock ingress. Channel projection runs after this resampling, with the original signed64 mean then Q15 toward-zero conversion. No duplicated resampler, codec, mixer, device, clock or capture. The stock pinned old voice and new clip replacement semantics remain intact.

Actual synthetic tiny nonmusical fixture builds a 441-frame PCM16 RIFF with independent byte fields and decodes using the real stable WangAudio decoder. At logical 48kHz, raw unconverted ingress stops after 441 samples; the explicit bridge provides 480 samples, full constant stereo output then stop. Identity 48kHz, explicit stereo left/right/mean, invalid output/source/profile/alignment/input cap/output cap preserve prior state; pinned old A100 and replacement B50 mix to150, detached new B50. Independent original prior 64-frame impulse at index31 is verified against WangAudio v0.23.0's `scripts/ResampleReference.py` (full 69 Q31 frames SHA256 c2a5efb2a4dd15e8486b9a4667d84ea871375fc905a68ea5a06ac7f52cc8f517). Independent Q15 stereo conversion full276B SHA256 fc492d4c007a819faffef4d0ce5d01e8610e0c0e8a83b339833f928d26c86bb0 matches every mixer byte.

This is an isolated developer proof, not a root package dependency or separately installed BlackEngine API. Its exact qualification projects only the public Engine `src/audio/AudioSystem.wang`, `Mixer.wang`, `ClipIngress.wang` at commit `1558e4e68275c2cbeeebab86e145c3b45819e302` and these experiment files into a private application root. The private application manifest (not Engine's root manifest) declares:

```toml
[package]
name = "blackengine-audio-rate-proof"
version = "0.1.0"
entry = "experiments/AudioClipRateBridge/AudioClipRateBridge.test.wang"

[dependencies]
Audio = { git = "https://github.com/neko233-com/wang-audio", tag = "v0.23.0" }
```

Use a separate sibling WANG_HOME outside that application root. Official Wang1.0.11 immutable Audio tag `6981798a2a7d9dfd0c6ae8bf452fdaa454408d34`, tree `c2edfa7557b6c9199a3056e96d0267b05f51b311`; official generated v3 lock SHA256 `7d1bfb78fcb2f88b5c4d8f7f829376d65cbebc212d3845b3e649ba05aeb92dd6`, transitive ByteCodec `e5fda831df8bcdfb8f518cdf58fb2223ad042fce`. Exact previously verified ByteCodec generation seeded into fresh cache, Audio itself freshly acquired at exact tag, all113 source/test bytes and clean Git tree checked before locked offline strict/test and afterwards. Initial same-root cache path refusal retained; corrected sibling projection actually passed official Mac ARM64 CWANG=0 strict823/38 zero and original3 each Source/WBC/native (9 actual), receipt `2a1763c3892cfe0b5c1946dd58d01906a369059e0b877138ed86be962ef76b45`.

The three authoritative runtime files now live under `packages/blackengine-audio-runtime/src/`; the original exact commit and qualification paths above remain historical evidence. After the sole-owner move, the same private immutable lock and three tests again passed Source/WBC/native.

No actual audio hardware, real clock, realtime performance, playback device, arbitrary-rate filter, automatic root integration or general audio quality claim.
