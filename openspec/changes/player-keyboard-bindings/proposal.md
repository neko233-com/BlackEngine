## Why
Let gameplay projects rebind keys without changing the input ABI.

## What Changes
Compile a strict sparse keyboard mapping for Windows, WebGPU and Android. No remapping of touch, controllers or system shortcuts; iOS hardware keyboards are out of scope.

## Capabilities
### New Capabilities
- `player-keyboard-bindings`: Let gameplay projects rebind keys without changing the input ABI.

## Impact
Windows lane owns tools/windows; browser lane owns web and tools/pack-web.ps1; engine lane owns tools/keyboard-map.ps1, Android, shared builds, reload and contracts.
