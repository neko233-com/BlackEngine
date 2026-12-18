## 1. Local implementation
- [x] 1.1 Check Windows release selection and installer configuration without producing artifacts.
- [x] 1.2 Verify selective library import, reuse, invalid data, and independent Wang lookup.
- [x] 1.3 Verify UI preset data, minimap, inventory and example pixels.
- [x] 1.4 Verify 2D shader controls and Windows GPU pixels.
- [x] 1.5 Document contracts and validate the change.

## 2. Separate distribution verification
- [ ] 2.1 Exercise extracted ZIP and installed MSI when distribution testing is requested.

Local evidence on Windows x64 / RTX 2080 SUPER
- tools/test-windows-release.ps1 -Source checked 37 fixture entries and 1241 planned paths in memory. No installer or archive was produced.
- tools/test-asset-library.ps1 resolved 4096 aliases for one object in one selected catalog, with 8192 group names. Both Wang modes read the sample image and 7680 PCM frames. Two tests passed in each mode.
- tools/test-ui-presets.ps1 passed six tests in each mode and reproduced three asset hashes. The 131072-marker sample scanned 512 and 128 markers at two zoom levels.
- tools/test-shader2d.ps1 passed two tests in each mode and 16 WGL pixel checks. tools/preview-field-guide.ps1 rendered the imported map and atlas from a temporary project. Input checks called the example's interaction logic directly.
- OpenSpec strict validation passed. No device audio playback or non-Windows rendering was exercised.
