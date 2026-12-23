---
name: vbuilder
description: Model, inspect, boolean-edit, convert, render, and export 3D parts and scenes with vbuilder, a pure Wang 3D modeling engine with its own agent-friendly pipe language, headless CLI and native GUI (Blender alternative). Use for solid parts, mechanical/print models, product-style previews, GLB/OBJ/STL assets for BlackEngine or game engines, or replacing Blender in a BlackEngine workflow.
---

# vbuilder — Wang 3D Modeling CLI + GUI (BlackEngine Default Skill)

`vbuilder` is an independent, public Wang repository (`https://github.com/neko233-com/vbuilder`, mirror `https://github.com/luodoctor/vbuilder`), checked out as the **sibling** directory `<BlackEngine>/../vbuilder`. It is written in pure Wang, provides both a headless CLI and a native GUI, and uses our own self-maintained pipe language **vbuilder-pipe** (`.vbuilder` files, explicit `|>` stages, borrowing the best industry pipe ergonomics without adopting Sculta-Pipe or Bob-Pipe syntax/specs; Bob is only a product/workflow competitor reference).

## 1. Auto-Pull & Setup (run on skill load if checkout is missing)

Materializing BlackEngine default skills (`pwsh -NoProfile -File <engine>/tools/default-skills.ps1 -Action Materialize -Project <project>` or `be skill materialize <project>`) **automatically pulls** the `vbuilder` git repo into `<BlackEngine>/../vbuilder` and builds its native CLI via content-addressed cache.

If loading this skill directly, run (pwsh 7.7+):

```powershell
pwsh -NoProfile -File <engine>/tools/ensure-vbuilder.ps1
# or through BlackEngine CLI:
pwsh -NoProfile -File <engine>/tools/be.ps1 vbuilder ensure
```

Output is one line of JSON (`blackengine.vbuilder-ensure/1`) with `repoDir`, `commit`, `binary`, `sha256`, `dirty`, `pulled`, `buildCached`.

Guarantees of `tools/ensure-vbuilder.ps1`:
- Default path is strictly the sibling `../vbuilder`, never inside BlackEngine, never a submodule or git worktree.
- Verifies `origin` matches `https://github.com/neko233-com/vbuilder` (override with `-RepoUrl` or explicit `-AllowForeignOrigin`).
- Never resets/cleans user work: dirty worktrees are fetched only (never pulled over), non-`main` branches are never switched or pulled; `-Offline` never touches the network.

## 2. Read the vbuilder-pipe Spec First

`vbuilder-pipe` is self-maintained: its own grammar, `|>` pipe semantics, `check` assertions, deterministic `mesh_hash`, and JSON schema. Always read the shipped spec instead of guessing from other 3D tools:

```powershell
pwsh -NoProfile -File <engine>/tools/be.ps1 vbuilder spec
pwsh -NoProfile -File <engine>/tools/be.ps1 vbuilder spec --help
```

Full documentation lives in the sibling checkout: `docs/agent-guide.md`, `docs/spec.md` (vbuilder-pipe language reference), `docs/language-design.md` (vbuilder-pipe design rationale), `docs/cli.md` (flags, exit codes, JSON schema), `AGENTS.md` (repo rules), and `skills/vbuilder/SKILL.md` inside the vbuilder repo.

## 3. Agent Loop (headless, debuggable, verifiable)

1. Write a `.vbuilder` vbuilder-pipe script (keep colored/material parts separate when materials differ; include `check` assertions such as `check watertight` and dimension/volume bounds).
2. **Debug by stage, not guesswork:** use `trace` (or `eval --trace`) and `--until-stage N` / `--stage N` to bisect any failing stage — read per-stage vertex/triangle counts, bbox, volume, open-edge status, and deterministic `mesh_hash`. Flags must come from `vbuilder spec`.
3. **Verify machine-checkably:** run `verify <file.vbuilder> --json` so the process exits non-zero on any failed `check` assertion or geometry defect (open edges, degenerate tris, non-finite coords). Two runs must produce the same `mesh_hash`.
4. Render a preview to inspect composition, then export final GLB (game engines / BlackEngine) and STL/OBJ (3D printing).

```powershell
# Passing CLI args directly runs the ensured binary (no network fetch on each CLI call):
pwsh -NoProfile -File <engine>/tools/be.ps1 vbuilder trace script.vbuilder --json
pwsh -NoProfile -File <engine>/tools/be.ps1 vbuilder verify script.vbuilder --json
pwsh -NoProfile -File <engine>/tools/be.ps1 vbuilder eval script.vbuilder --until-stage 3 --render build/stage3.png
pwsh -NoProfile -File <engine>/tools/be.ps1 vbuilder eval --json script.vbuilder
pwsh -NoProfile -File <engine>/tools/be.ps1 vbuilder eval --strict --scene --out build/part.glb --render build/part.png script.vbuilder
pwsh -NoProfile -File <engine>/tools/be.ps1 vbuilder inspect --json build/part.stl
pwsh -NoProfile -File <engine>/tools/be.ps1 vbuilder convert build/part.obj -o build/part.glb
```

Do not pass `.pipe` or Sculta/Bob-specific syntax; only use vbuilder-pipe constructs listed in `vbuilder spec`.

### Cross-platform (macOS / Linux / Windows)

- vbuilder CLI and GUI run on macOS (arm64), Linux (x86_64) and Windows (x86_64). Windows PE binaries (CLI and GUI) can be cross-compiled on macOS or Linux without MSVC/Windows SDK using Wang's embedded PE linker: `pwsh -NoProfile -File ../vbuilder/scripts/build.ps1 -Target windows -WithGui` (outputs go to `build/windows/bin/` and never overwrite host binaries; verified natively on Windows x86_64).
- Linux cross builds from macOS (require `zig`, e.g. `brew install zig`; `scripts/build.ps1` auto-generates `zig cc` wrappers in `build/.cross-cc/` when `TARGET_CC` is unset, or fails with a clear install hint instead of `stdio.h` errors):
  - Linux GUI cross: `pwsh -NoProfile -File ../vbuilder/scripts/build.ps1 -Target x86_64-unknown-linux-gnu -WithGui` → dynamic glibc ELF (`ld-linux-x86-64.so.2`) that supports `dlopen` of X11/GLX; verified running natively on Ubuntu Xvfb.
  - Linux static CLI cross (no GUI): `pwsh -NoProfile -File ../vbuilder/scripts/build.ps1 -Target linux -Force` → static musl ELF with no loader dependencies, runs on stock Ubuntu. Never pass `-WithGui` to musl targets (`linux`, `linux-arm64`, `*musl*`): static musl cannot `dlopen("libX11.so.6")` and `scripts/build.ps1` rejects it with an explicit error.
- Linux arm64 (`linux-arm64`) cross compiles/links static AArch64 ELF; real-run requires an arm64 Linux runner (or qemu-aarch64) and is otherwise `[blocked]`.
- Full cross-platform matrix and cross-build notes live in `<BlackEngine>/../vbuilder/docs/platforms.md`. `mesh_hash` hashes a canonical view of 1e-4-quantized vertex positions and winding-preserving triangle corner coordinates, so it is invariant to vertex numbering, list order, and BSP polygon order. Verified canonical baseline hashes (identical across Windows x86_64 cross, Linux x86_64 cross gnu/musl, macOS arm64 native, and Linux native): `mug=321782107`, `quad_plate=1641224250`, `hex_nut=139328182`, `gear_mount=1660686843`. For complex multi-cut examples `bracket` (`tris=1072`, volume `18802.453947`, `boundary_edges=0`) and `flange` (`tris=9334`, volume `20988.406248`, `boundary_edges=0`) cross-compiler baselines match between Win64 and Linux gnu/musl cross builds (`bracket=505606639`, `flange=1066192801`) while native arm64/x86_64 compiler paths can differ slightly on exact 1e-4 quantization grid boundaries; check `volume`/`tris`/`boundary_edges` alongside `mesh_hash`.
- Keep `--out` and `--capture` paths inside the current working directory (Wang `fs` sandbox; `../` outside cwd raises `SandboxViolation`); GUI `--capture` writes BMP on all three OSes (convert to PNG with a host tool if needed).

## 4. GUI / Live Preview (interactive desktop)

Run in an interactive desktop session (macOS AppKit / Windows Win32 / Linux X11-GLX; do not kill after 60 s). On Linux, native AOT GUI must NOT be linked `-static` when it calls `dlopen` (static glibc + `dlopen` causes duplicate-libc SIGSEGV). Upstream Wang `main` commit `bd2822e5` (and newer) links glibc Linux AOT programs referencing `Ptr.Resolve`/`wang_ffi_resolve` dynamically and keeps pure CLI / musl targets static — with it both Linux native GUI and macOS-cross-built gnu GUI run directly on Xvfb + llvmpipe (verified exit 0, non-black screenshots). With an older unpatched Wang compiler, apply `patches/wang-linux-dlopen-dynamic.patch` or cross-build `-Target x86_64-unknown-linux-gnu -WithGui`.

```powershell
# Preferred entry when built:
pwsh -NoProfile -File <engine>/tools/be.ps1 vbuilder gui script.vbuilder
# Or from the sibling checkout using the repo GUI script if provided:
pwsh -NoProfile -File ../vbuilder/scripts/run-gui.ps1
```

Distinguish headless tests / offscreen PNG renders from verified interactive window evidence; report the latter only when actually observed.

## 5. BlackEngine Asset Integration

- Export `.glb` into the BlackEngine project's `assets/` directory, then validate/bind with `be asset gltf <project> assets/<file>.glb` (GLB carries PBR materials and scene nodes).
- Never overwrite existing project assets blindly: write to a new file first, inspect size/triangle budget and checks, then replace or import.
