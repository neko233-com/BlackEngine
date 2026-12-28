#requires -Version 7.7
# Check the platform libraries independently. The executable only reaches a
# subset of public functions, and a successful ordinary build is insufficient.
[CmdletBinding()]
param([string[]]$File = @(
    'src/platform/ImeWin32.wang', 'src/platform/WindowWin32.wang',
    'src/ui/Gdi.wang', 'src/ui/TextField.wang', 'src/ui/TextFieldView.wang',
    'src/graphics/GpuScene.wang', 'src/editor/Desktop.wang',
    'src/tools/TweenPreviewCli.wang', 'tests/Desktop.test.wang',
    'tests/GpuScene.test.wang', 'tests/TextFieldView.test.wang'
))
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../scripts/guard.ps1"
$wang = Get-Wang
$root = Split-Path -Parent $PSScriptRoot
$failed = 0
foreach ($unit in $File) {
    $path = [IO.Path]::GetFullPath($unit, $root)
    & $wang check $path --ownership
    if ($LASTEXITCODE -ne 0) {
        Write-Warning "Strict ownership failed for $unit"
        $failed++
    }
}
if (!$File.Count -or $failed) { throw "Strict ownership failed on $failed of $($File.Count) entries" }
Write-Output "Strict ownership passed on $($File.Count) entries"
