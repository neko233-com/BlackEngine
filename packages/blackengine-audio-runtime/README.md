# BlackEngine AudioRuntime 0.1.0

Wang 1.0.11; BlackEngine >=0.5.0. A pure PCM clip/playback owner entry, independent of the separate configuration-oriented `blackengine-audiomixer` package.

`AudioRuntime.wang` delegates to the sole stock `AudioSystem.wang` / `Mixer.wang` / `ClipIngress.wang`. No alternate buffer, DSP, compatibility shim, device, or resampler. Its package entry exposes the following bounded stock operations:

- `AudioNew`, `AudioLoadClip`, `AudioReplaceClip`: explicit Q15 mono clip owner.
- `ClipLoadDecodedQ31`, `ClipReplaceDecodedQ31`: caller-owned complete signed Q31LE bytes; choose `ClipMonoPolicy()`, `ClipStereoLeftPolicy()`, `ClipStereoRightPolicy()`, or `ClipStereoMeanPolicy()`. Checked limits and original signed64 mean then toward-zero Q15 conversion; no automatic sample-rate conversion.
- `AudioPlay`, `AudioStop`, `AudioMix`: explicit playback and output stereo little-endian byte-list generation; old voices retain their pinned clip when it is replaced.
- `AudioClipLength`, `AudioClipSampleRate`, `AudioSourceIsStopped`, `AudioLastCode`: status. The sample rate is metadata; the caller chooses its output-rate policy.

A local dependency name can be `AudioRuntime` with a manifest path pointing to this directory. Use the returned owner with inferred type, or direct internal module imports in the Engine graph; this entry does not re-export the entire lower-level mixer API.

The original 30 core cases are moved here unchanged except import path literals. The qualified private move used 81 existing core/duplex/safe cases, passing 81 each Source/native and 78 WBC. WinmmPlan's 3 WBC tests remain unsupported with the same pre-existing E_WBC_INCOMPLETE error; they did not run. The private named local dependency marker passed 1 each Source/WBC/native, and the immutable rate proof retained 3 each. Seven existing business/tool strict checks returned identical pre/post legacy-module-name/alias-case diagnostics; no runtime qualification of those graphs. Actual private receipt `b08a0ab0ef94d3ca71a50d46e9a19e1ae3fd5553a579b99b9ffb698abe70a56c`. No physical device, clock, realtime performance, full Engine release or other-platform claim.
