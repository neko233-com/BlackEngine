## Why
Ship the characters a game needs rather than relying on a platform-specific system font or copying 24 MiB of source fonts. Keep the prior ASCII renderer intact.

## What Changes
- Add an offline, deterministic-order font asset compiler for two redistributable TrueType sources.
- Define the BEF1 grayscale atlas exchange contract for a separate Wang runtime.

## Capabilities
### New Capabilities
- `font-cook`: offline corpus-based bilingual atlas generation.

## Impact
Only tools/cook-font.ps1, tools/test-font-cook.ps1 and docs/font-cook.md. Other lanes own the Wang runtime and integration proof.
