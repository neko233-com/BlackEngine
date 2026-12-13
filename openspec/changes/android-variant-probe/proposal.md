## Why
Android currently ships native code and signed data. Developers need evidence that Wang game sessions can survive a compatible native module change without downloading or trusting arbitrary code.

## What Changes
- Add a developer-only APK probe with two precompiled Wang modules.
- Transfer bounded snapshots on the GL thread and reject broken migrations.

## Capabilities
### New Capabilities
- `android-variant-probe`: state transfer between two packaged Wang variants.

## Impact
Android private packer and tests only. Not a live code distribution feature.
