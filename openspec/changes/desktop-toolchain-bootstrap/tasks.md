## 1. Release preparation

- [x] 1.1 Capture missing bootstrap entry and cover a fresh installation with no compiler or Git in PATH.
- [x] 1.2 Create the release lock and restrict the staged GUI payload to reviewed data.

## 2. Runtime

- [x] 2.1 Verify offline startup, idempotence, an explicit local mirror, corruption refusal and retry in a private lease.
- [x] 2.2 Verify a real Wang import against the prepared local GUI path without Git.
- [x] 2.3 Record untested host, network and installer boundaries in docs/bootstrap.md.
- [x] 2.4 Validate the prebuilt macOS desktop probe without Wang, Git or cc on PATH and reject same-size tampering.
- [ ] 2.5 Verify on Windows and Linux hosts, including their native application formats.
- [ ] 2.6 Verify published HTTPS assets and signed installer delivery once available.

## 3. Acquisition and optional apps

- [x] 3.1 Exercise the job bounds, local dual-file mirror, ordered diagnostics, empty transfer list on reuse, failure cleanup and retry with `tools/test-bootstrap.ps1` on macOS arm64.
- [x] 3.2 Resolve a staged WangFetch with an empty tool search path and a missing source compiler on macOS arm64.
- [ ] 3.3 Verify real parallel HTTPS compiler and GUI transfers from published release media.
- [x] 3.4 On macOS arm64 run `tools/test-bootstrap-transport.ps1` to observe two simultaneous loopback TLS starts, ordered failure, a local retry and no additional connections during reuse. This does not cover successful HTTPS bodies.
- [x] 3.5 Reproduce the unpublished generation left after a failed pointer replacement, clean only that generation, and verify lease contention, previous version and same-digest directory preservation with the same small fixture.

## 4. Compiler selection

- [x] 4.1 Document explicit development inputs, `WANG_EXE`, the sibling release default and the installed manifest boundary in [bootstrap.md](../../../docs/bootstrap.md).
- [x] 4.2 In the previous M4 Full readiness run, verify the private compiler digest matches the staged input after offline setup and reuse with an empty consumer tool search path.
- [x] 4.3 Check source override rejection and compiler choice using [inert resolver inputs](../../../scripts/test-wang-resolver.ps1). Verify the [actual Full installation](../../../docs/bootstrap.md#定向复验) ignores invalid external `WANG_EXE` and `-WangExe` overrides and keeps the verified private compiler on macOS arm64.
