## Why
Windows Player currently ships a WGL host. Determine whether a native D3D12 device can render the same authored geometry on Windows, independently of the decision to ship a new backend.

## What Changes
- Make Windows build intent and backend capabilities explicit; use a separate opt-in hardware readback path.
- Compile a Wang AOT device probe, a clip stream converter and a static scene readback using the normal BE2 cooker.
- Do not change other platform builds or the shipped device registry.

## Impact
Windows build tooling, hardware tests and graphics documentation. No project format or runtime migration.
