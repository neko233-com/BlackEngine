## Context

The source editor declares a Git tag. Wang's Git resolver needs an actual repository and Git. The installed host can instead bind an already verified GUI tree as a path dependency.

## Goals / Non-Goals

Support native, local setup with no global package installs or PATH changes. No compiler build, remote lock discovery, or alternative Git credentials.

## Decisions

The installed resolver checks the trusted bundle first, verifies the selected compiler and GUI, and never changes to a developer executable after a failure. In a source checkout, use the explicit compiler accepted by the entry point, then `WANG_EXE`, then the sibling `../wang/target/release/wang[.exe]`. Invalid overrides stop selection. The low-level bootstrap Stage always requires an explicit `-Wang` input.

The trusted installer includes a local runtime manifest. Only the release stage reads the existing GUI checkout and checks its origin, tag, commit and contents. Release artifacts are one executable and a data-only archive. Each has a byte count and SHA-256. An independent ordered file digest verifies the unpacked GUI every time. A local mirror or HTTPS may supply only those artifacts. Publication moves a fresh verified generation into place, then atomically changes its pointer. No older generation is deleted.

Optional applications live under the installation's target-specific `bin` directory. Names map to a fixed set of files. Staging requires an independently supplied digest and checks the native machine header. These applications are never fetched from a mirror. Verify and Prepare check all declared applications. Direct retrieval validates the selected file before returning its path and digest. The caller controls dispatch through the existing process guard.

## Risks / Trade-offs

Distribution must authenticate the installer and its manifest. A hash obtained from a mirror would permit substitution. Read-only installs use the current user's private data directory. Disk cleanup of obsolete generations is deliberately separate from startup.

## Transfer and recovery

The installation exposes `be setup --offline --jobs 2` and `be setup --verify`. The PowerShell host validates the runtime manifest and registered local apps before handling the cache. A verified generation has no transfers. A fresh generation stages two assets, the GUI archive and compiler. The job limit is 1–4, with only two possible independent transfers today. One job and an intact default bundle use the serial path. A local mirror uses asynchronous file I/O. HTTPS workers have independent deadlines and reject mirror redirects. The owner waits for all started transfers, collects errors in queue order and verifies the extracted GUI digest before publication.

WangFetch is a separate, optional prebuilt program. Runtime mirrors do not install it. Git repository mirrors and toolchain asset mirrors have different formats and trust sources.
