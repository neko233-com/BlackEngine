# Windows wide embedded PNG (opt-in)

The default texture limits and formats are unchanged. `-WideEmbeddedPng` is an
explicit experimental Windows 3D project-player option for **one static PNG**.
The PNG is cooked to a single uncompressed RGBA8 BTX1 layer, not BC7. Both
dimensions must be 1–4096 and their product at most 8,388,608 pixels. Encoded
PNG input is limited to 32 MiB; the largest BTX1 is 33,554,444 bytes, including
its 12-byte header. This is a per-resource bound, not a total process-memory
budget: cooking, caching, resource embedding, upload and recovery can each
hold copies. Large assets therefore increase build time, executable size and
CPU/GPU memory use. Test on target hardware before shipping.

For example, given a compatible project whose selected graph texture is one
PNG (or a separately selected PNG texture):

```powershell
pwsh ./tools/player.ps1 windows -Project <project-directory> -WideEmbeddedPng
```

Normal project, SDK and platform qualification requirements still apply. The
option cannot be used for sprites, editor play, readback-only, bundles,
signed-code or presentation channels. It does not increase limits for signed,
local, remote or offline updates. It does not enable mipmaps, anisotropic
filtering, block compression, tiling, or prove final image quality. PNG support
follows the existing decoder; animated PNG and transparency-key chunks are
rejected. Other platforms and ordinary builds retain their prior limits.

The lightweight Wang importer contract can be checked with:

```powershell
$env:CWANG = '0'
wang test tests/wide-png-contract/src/WidePng.test.wang --strict -j 1
wang test tests/wide-png-contract/src/WidePng.test.wang --strict -j 1 --native
wang test tests/wide-png-contract/src/WidePng.test.wang --strict -j 1 --wbc
wang test tests/wide-png-contract/src/WideBoundary.test.wang --strict -j 1 --native
```

These tests do not substitute for a qualified end-to-end Player build, GPU
validation, signed-update regression, or device-loss testing.
