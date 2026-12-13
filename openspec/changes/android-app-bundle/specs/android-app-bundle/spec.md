## ADDED Requirements
### Requirement: Native Android App Bundle
The Android builder SHALL export a signed validated AAB on explicit request with the project's installation identity, gameplay and assets intact and uncompressed 16 KiB aligned native split delivery configured.
#### Scenario: AAB export
- **WHEN** the project author selects AppBundle
- **THEN** the signed base module contains both native ABIs, launcher icons, project identity, compiled code and selected assets, without a WebView, Wasm fallback or frame sampler
#### Scenario: Incompatible request
- **WHEN** a non-Android target or frame probe requests AppBundle, the requested tool is missing or signing or bundle verification fails
- **THEN** the build fails without publishing a replacement artifact or falling back to APK
### Requirement: Device split verification
The test SHALL verify the package and all installed splits from the generated AAB on the specified local MuMu instance without replacing any pre-existing app.
#### Scenario: Fresh 2D or 3D project
- **WHEN** the isolated test runs
- **THEN** the matching base and x86_64 split are installed together, their digests match on device and native gameplay renders verified frames with the expected project identity and resources
#### Scenario: Unknown split or changed payload
- **WHEN** a split is missing, unexpected or its bytes do not match the generated set
- **THEN** reject verification
