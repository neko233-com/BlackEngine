## 1. Native launch

- [x] 1.1 Reject ambiguous installation paths and profile collisions.
- [x] 1.2 Resolve the executable and initialize a writable sample without replacing existing content.
- [x] 1.3 Verify real headless load, reopen, failed first use and explicit source commands.
- [x] 1.4 Check view-bound pointer consumers in production and recording source trees.
- [ ] 1.5 Verify foreground launch, pointer capture, keyboard navigation and drag release on each desktop.

## 2. Windows Full root entry

- [x] 2.1 Check the root executable name, target, release, editor identity and both sets of private typeface records. Preserve the canonical entry point.
- [x] 2.2 Check the actual two executables and four TTF files with bounded streaming reads before private project creation. Add a guarded Windows-only test for byte changes.
- [x] 2.3 Exercise valid and malformed metadata with strict VM and native tests, including large Full inventories.
- [ ] 2.4 Run `editor/tests/InstalledStartupAlias.ps1` on a trusted Windows x64 Full tree. Confirm interactive double-click and private typeface selection separately.

## Windows alias evidence

macOS ARM64, release Wang `34E528581AFFD17634AEDD852C0F0611464FC35A9F129D60D2B53010D896DF4C`. A missing alias resolver and acceptance of matching malformed releases both failed first. Strict VM and native each passed 4 tests in `tests/InstalledStartup.test.wang`. Ownership passed for 19 modules and 840 functions. One additional native test used the 450 actual inventory path names from the Windows Full plan with synthetic digests, producing a 44,255-byte inventory. The PowerShell test parsed and rejected a non-Windows host before accessing its input. Windows CNG, process startup, fonts, ZIP and MSI delivery are unverified.

## Local evidence

macOS ARM64, debug Wang 3e9dd23f and locked wang-gui v0.4.0. Staged a local prebuilt
Editor in a temporary installation with an isolated user profile. With an empty
PATH and unrelated working directory, `Editor --startup-check` loaded Demo3D.
All 26 copied files matched the seed by SHA-256. Reopening preserved a project
edit. `Editor --engine ROOT --project PROJECT --inspect game` also loaded the copy.
A restricted WANG_SANDBOX, a malformed scene, a colliding directory, a symlink,
an unwritable parent and a missing final seed file failed without overwriting
work. Restoring the missing file allowed a clean retry.

`pwsh -NoProfile -File ./editor/tools/verify-headless.ps1 -Only installed_startup,audio_player,script_ide`
passed 15 tests in each of VM and native mode. A staged recording backend passed
`wang check src/main.wang --ownership` across 209 modules. No foreground window,
input simulation, installation, signing, Windows or Linux execution was tested.
