# BlackEngine test gate: interpreter suite + native AOT smoke. No CI.
param(
    [int]$Jobs = 4,
    [switch]$SkipNative,
    [switch]$SkipVisual
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
. (Join-Path $root 'tools/wang.ps1')
$wang = Get-Wang

Push-Location $root
try {
    $failed = 0
    if ($IsWindows -and !$SkipNative) { & "$PSScriptRoot/prepare-shots.ps1" }

    # demos/ contains independent repositories. Run their gates on template
    # copies, never from the engine's working directory or inside a gitlink.
    "== interpreter suite =="
    & $wang test tests -j $Jobs 2>&1 | ForEach-Object { "  $_" }
    if ($LASTEXITCODE -ne 0) { $failed += 1 }

    if (-not $SkipNative) {
        "== native aot suite =="
        $unsupported = 0
        & $wang test tests -j $Jobs --native 2>&1 | ForEach-Object {
            if ($_ -match "native: .* unsupported:") { $unsupported++ }
            "  $_"
        }
        if ($unsupported) { Write-Warning "$unsupported file(s) unsupported; native coverage incomplete" }
        if ($LASTEXITCODE -ne 0 -or $unsupported) { $failed += 1 }
    }

    if ($failed -ne 0) { throw "$failed gate(s) failed" }

    if ($IsWindows -and !$SkipNative -and !$SkipVisual) {
        "== visual gallery gate =="
        & "$root/tools/visual-gallery.ps1" -SkipFixtures 2>&1 | ForEach-Object { "  $_" }
        if ($LASTEXITCODE -ne 0) { $failed += 1 }
        if ($failed -ne 0) { throw "$failed gate(s) failed" }
    }
    "all gates green"
}
finally {
    Pop-Location
}
