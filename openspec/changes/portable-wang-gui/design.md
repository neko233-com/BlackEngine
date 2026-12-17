## Decisions
The editor uses the `v0.1.0` Git tag in `editor/wang.toml`. The lock file `editor/wang.lock` records the full commit `f6d60a6c37ef3bd016a511949d67410119e589aa`.

Run `pwsh -NoProfile -File tools/prepare-gui.ps1` from the repository root on first use or after a cache miss. In ordinary builds, `Get-BeGuiRoot` in `tools/resolve-gui.ps1` verifies the stored checkout locally. Editor sources, BlackEngine Sans and Serif under `fonts/private`, and the associated licenses come from that checkout. The game font cooker `tools/cook-font.ps1` reads engine assets under `assets/fonts` to produce BEF1 fonts independently.

Recording and MSI staging replace the GUI binding only in temporary manifests. A sibling development checkout is unnecessary.

## Risks
Missing, modified or mismatched dependencies stop the build. Test fixtures cannot establish hardware support. The GUI project owns component specifications, tests and platform implementation.

To upgrade, select a published tag in `editor/wang.toml`, explicitly run `wang get --update editor` at the repository root, then check the locked origin, tag and full commit against that release. Verify the local checkout and affected tests before committing both files together.
