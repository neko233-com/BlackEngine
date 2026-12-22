## Why

Desktop companions need predictable interaction when the display layout, scale or window focus changes. A game should be able to exercise those decisions without a desktop session or native GUI library.

## What Changes

- Provide a pure Wang package for fixed-step motion, click and drag arbitration, logical hit regions and work-area recovery.
- Provide a separately locked Wang GUI example with original procedural art, a bounded HD preview and an optional macOS floating window.
- Reuse the procedural art for opt-in Win32 and X11 binary window regions. Keep the desktop shape entry separate from transparency and expose a windowless smoke check.
- Check native rendering against the application's own back buffer. Describe unsupported desktop integrations separately.

## Capabilities

### New Capabilities

- `desktop-pet` covers the simulation, display adapter contract and interactive preview.

## Impact

The package and its tests live under `packages/DesktopPetFramework/`. The engine defaults, existing applications and user preferences remain unchanged.
