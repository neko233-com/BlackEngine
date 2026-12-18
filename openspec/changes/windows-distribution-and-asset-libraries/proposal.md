## Why
Developers need a portable Windows toolchain and reusable Wang game libraries for art, audio, UI and sprite effects across projects of different sizes.

## What Changes
- Use a single Windows payload with portable output by default and explicit MSI opt-in. Inspect plans without creating artifacts or installing software.
- Add selective asset groups, a lazy Wang lookup API, small reusable UI presets and a 2D shader package.

## Impact
Local PowerShell 7 tools and optional Wang packages. No CI service, remote package fetch or changes to existing game asset graphs.
