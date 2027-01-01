# Experimental Windows static two-texture test

This is a **non-release**, local D3D12 component experiment. It does not run the
qualified Windows build, validate installation, change the signed-update path,
or demonstrate a complete game. The normal preview/cooker entry points retain
their existing Windows Wang qualification checks. Do not describe this manual
component build as an official release or as a substitute for that gate.

The test uses a previously built, independently obtained 0.5.0 wide-texture
research host and SDK snapshot. These are **not included** in this repository.
`build.ps1` requires their paths and checks the exact SHA-256 pins in its source;
it will refuse other inputs rather than automatically replacing the pins. The
inputs, the engine checkout and optional image snapshots must all be inside a
single trusted workspace root. The local compiler, installed Wang package
cache, MSVC, Windows SDK (including `rc` and `fxc`), and an x64 D3D12 hardware
adapter are prerequisites. Existing official compiler and SDK checks are not
weakened or changed by this test.

With PowerShell 7, set `$env:CWANG='0'` and configure a Wang package cache
containing this checkout's already verified dependencies. From the engine
checkout, provide the **existing trusted local** research directories:

```powershell
$workspace = '<absolute workspace root containing all three directories>'
$wideLab = '<absolute path to the existing wide-gpu-lab>'
$templateRun = '<absolute path to the existing player-work template run>'
pwsh -NoProfile -File tests/windows-static-two/test-options.ps1
if ($LASTEXITCODE -ne 0) { throw 'Preview-option rejection failed' }
$buildOutput = @(pwsh -NoProfile -File tests/windows-static-two/build.ps1 `
    -WorkspaceRoot $workspace -WideLab $wideLab -TemplateRun $templateRun)
if ($LASTEXITCODE -ne 0) { throw 'Component build failed' }
$line = @($buildOutput | Where-Object { $_ -like 'RUN_DIRECTORY=*' })
if ($line.Count -ne 1) { throw 'Expected one new run directory' }
$run = $line[0].Substring('RUN_DIRECTORY='.Length)
pwsh -NoProfile -File tests/windows-static-two/test-paths.ps1 `
    -WorkspaceRoot $workspace -WideLab $wideLab -TemplateRun $templateRun
if ($LASTEXITCODE -ne 0) { throw 'Linked-path rejection failed' }
pwsh -NoProfile -File tests/windows-static-two/test-inputs.ps1 -RunDirectory $run
if ($LASTEXITCODE -ne 0) { throw 'Input rejection failed' }
pwsh -NoProfile -File tests/windows-static-two/test-wire.ps1 -RunDirectory $run
if ($LASTEXITCODE -ne 0) { throw 'Wire validation failed' }
pwsh -NoProfile -File tests/windows-static-two/test.ps1 -RunDirectory $run
if ($LASTEXITCODE -ne 0) { throw 'D3D12 comparison failed' }
```

By default, the build generates two differently sized **synthetic** BTX1
textures in a new ignored `build/static-two-gpu/run-*` directory. To test two
already decoded real BTX1 snapshots instead, add `-Texture0`, `-Texture1`,
`-Texture0Sha256` and `-Texture1Sha256` to the build command. Both inputs and
both digests are required, and source hashes are rechecked after packing.
Never commit user images, the generated textures, binaries or readback frames.
Generated EXEs embed the test images and are also kept in the ignored directory.

The two BEM3 triangles have separate layer codes. Two additional single-triangle
white reference renders establish independent coverage masks. The D3D12 output
must match the original single-texture shader reference **for the assigned
layer in each mask**, within one channel value; masks must not overlap or miss
any differing reference pixel. An intentionally reversed texture set must fail
both area comparisons. The test also exercises the unchanged default rendering
path, default wide-texture rejection, rejection of external BTX/BTS replacement,
and a test-only simulated device removal followed by frame comparison.
`test-wire.ps1` separately compiles the exact emitted decoder and checks
synthetic malformed headers, extent/size limits and truncated/trailing data.

The SHA and path checks protect against accidental input drift; the experiment
is **not a security sandbox against a malicious concurrent local process**.
The output is one hardware's hidden 960×540 readback, not a visual-quality,
4K, input, cross-display, security-update or full Player acceptance result.
