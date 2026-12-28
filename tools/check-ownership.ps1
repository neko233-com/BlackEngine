#requires -Version 7.7
# Check the platform libraries independently. The executable only reaches a
# subset of public functions, and a successful ordinary build is insufficient.
[CmdletBinding()]
param(
    [switch]$Engine,
    [string[]]$File = @(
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
if ($Engine) {
    if ($PSBoundParameters.ContainsKey('File')) { throw 'Select either -File or -Engine.' }
    $File = @(Get-ChildItem -LiteralPath "$root/src" -Recurse -File -Filter '*.wang' |
        Sort-Object FullName | ForEach-Object { $_.FullName })
}
$failed = 0
foreach ($unit in $File) {
    $path = [IO.Path]::GetFullPath($unit, $root)
    $output = & $wang check $path --ownership 2>&1
    if ($LASTEXITCODE -ne 0) {
        Write-Warning "Strict ownership failed for $unit"
        $output | ForEach-Object { Write-Output $_ }
        $failed++
    }
}
if (!$File.Count -or $failed) { throw "Strict ownership failed on $failed of $($File.Count) entries" }
Write-Output "Strict ownership passed on $($File.Count) entries"
