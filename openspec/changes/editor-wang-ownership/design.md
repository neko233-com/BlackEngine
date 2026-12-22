## Context

The original macOS diagnostic run used the sibling debug build and reported 4,602 errors at `editor/src/main.wang`. These comprised 4,378 borrowed writes, 168 borrowed escapes and 56 moved value uses. A later check reached zero ownership diagnostics across 209 modules and 5,243 functions. Keep these historical observations separate from the current Release run.

## Decisions

Use state methods for edits to owned slots. Copy small external input records on receipt, or pass stable indices under a documented owner. Do not clone a scene or framebuffer on a draw path. Preserve explicit native resource release. Keep public PascalCase entry points for independent modules and reserve the language entry `main` and pinned dependency identifiers.

Panels expose repaint requests through `TakeRepaint()`. Workspace consumes these requests and asks the window manager to change input blocking through `BlockInput`. A panel does not write through a borrowed GUI reference.

Use `Get-Wang` before changing working directories. In a checkout, an explicit compiler path supplied by a supporting command takes precedence over `WANG_EXE`. Otherwise resolve only the sibling Release executable for the current host. The emitter switch asks callers to probe the selected compiler. In an installation, verify the bundled toolchain first and ignore external compiler selections.

Browser and Workspace retain full project-relative source and target paths. `Host.AssetRefactorPaths` checks both paths and sidecar capacity. For a rename, reconstruct the destination from the source directory and the supplied leaf, require an exact match, then pass only the leaf to the script. For a move, keep the complete destination. Validate this boundary without starting a process.

## Verification

Read the strict JSON diagnostics from the latest sibling compiler. After each impacted group, test the affected narrow entry and state transition. Verify the composed entry when inputs change. Repair a failing group before graphics. Skip full package, install and unrelated matrices.

The macOS arm64 Release SHA-256 was `DDB5D058041CF9B4A0AD36F05790B3DF0F9F921CE8D64C1FB5475DEB7E77829F`. With the existing `wang-gui v0.4.0` lock at `d5f037eefcd5cc2ed35bdf85750c167936e8bda3`, the guarded check of `src/main.wang --ownership` from `editor/` passed for 210 modules, 5,289 functions and 486 structs. The check covered dependencies reachable through this entry.

The isolated desktop Full staging test used 122 files and eight applications. With an empty consumer PATH, two startup checks created and reused a Demo3D project in 1,693 ms combined. Offline preparation and verification took 373 ms combined, with the same compiler digest. The separate graphics probe reported `rgba8` offscreen. Full here names the distribution profile. No interactive window, system installation or complete Editor suite was exercised. See [commands and scope](../../../docs/editor-production.md).
