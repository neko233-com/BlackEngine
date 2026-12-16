# BlackEngine test gate: interpreter suite + native AOT smoke. No CI.
param(
    [ValidateRange(1, 8)][int]$Jobs = 4,
    [switch]$SkipNative,
    [ValidateRange(1, 86400)][int]$TimeoutSeconds = 1200
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
. "$PSScriptRoot/guard.ps1"
$wang = Get-Wang

# Wang uses <project>/.wang-tmp even if TEMP is set. Keep local clone
# fixtures, generated scene files and test executables inside one lease.
$run = New-BeRunCache
$originalPath = $env:PATH
$entered = $false
try {
    # git-next currently creates a partial clone on --depth 1 --branch.
    # Package tests require full Git for Windows, scoped to these child processes.
    $gitExe = Get-Command git.exe -All | Where-Object { $_.FileVersionInfo.ProductName -eq 'Git' -or $_.FileVersionInfo.FileDescription -eq 'Git for Windows' } | Select-Object -First 1
    if ($gitExe) { $env:PATH = (Split-Path $gitExe.Source) + ';' + $originalPath }
    $suiteDir = New-Item -ItemType Directory -Path (Join-Path $run.FullName 'build-suite')
    foreach ($item in 'wang.toml','README.md','src','tests') {
        Copy-Item -LiteralPath (Join-Path $root $item) -Destination $suiteDir.FullName -Recurse
    }
    Push-Location $suiteDir.FullName
    $entered = $true
    $failed = 0

    foreach ($suite in 'interpreter', 'native') {
        $arguments = @('test', '.', '-j', "$Jobs")
        if ($suite -eq 'native') {
            if ($SkipNative) { break }
            $arguments += '--native'
        }
        "== $suite suite =="
        try {
            Invoke-BeProcess -FilePath $wang -ArgumentList $arguments -TimeoutSeconds $TimeoutSeconds |
                ForEach-Object { "  $_" }
            if ($suite -eq 'interpreter') {
                # The verifier's unit tests must not depend on test file order.
                # Independently compare *new* renderer outputs with known frames.
                foreach ($shot in 'engine-frame','urp-full','urp-minimum') {
                    $expected = Get-FileHash -LiteralPath "tests/fixtures/visual/$shot.png"
                    $rendered = Get-FileHash -LiteralPath "build/shots/$shot.png"
                    if ($expected.Hash -ne $rendered.Hash) { throw "Renderer changed: $shot" }
                    "  $shot.png matches reference"
                }
            }
        } catch {
            Write-Warning "$suite suite failed: $_"
            $failed += 1
        }
    }

    if ($failed -ne 0) { throw "$failed gate(s) failed" }
    "all gates green"
}
finally {
    if ($entered) { Pop-Location }
    $env:PATH = $originalPath
    Close-BeRunCache $run
}
