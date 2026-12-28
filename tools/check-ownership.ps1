#requires -Version 7.7
# Check the platform libraries independently. The executable only reaches a
# subset of public functions, and a successful ordinary build is insufficient.
[CmdletBinding()]
param(
    [switch]$Engine,
    [switch]$Packages,
    [string[]]$File
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../scripts/guard.ps1"
$wang = Get-Wang
$root = Split-Path -Parent $PSScriptRoot
if ($Engine -or $Packages) {
    if ($PSBoundParameters.ContainsKey('File')) { throw 'Use -File or select one or both source groups.' }
    $File = @(
        if ($Engine) {
            Get-ChildItem -LiteralPath "$root/src" -Recurse -File -Filter '*.wang' |
                Sort-Object FullName | ForEach-Object { $_.FullName }
        }
        if ($Packages) {
            # Check package sources with their own manifest and dependency
            # pins. The reward demo also exercises the four Git dependencies.
            foreach ($package in Get-ChildItem -LiteralPath "$root/packages" -Directory | Sort-Object Name) {
                $source = Join-Path $package.FullName 'src'
                if ([IO.Directory]::Exists($source)) {
                    Get-ChildItem -LiteralPath $source -Recurse -File -Filter '*.wang' |
                        Sort-Object FullName | ForEach-Object { $_.FullName }
                }
            }
            'examples/optional-gameplay/src/main.wang'
            'examples/optional-gameplay/tests/Reward.test.wang'
            'tests/OfficialLibraries.test.wang'
            'tests/SharedLibraries.test.wang'
        }
    )
} elseif (!$PSBoundParameters.ContainsKey('File')) {
    $File = @(
        'src/platform/ImeWin32.wang', 'src/platform/WindowWin32.wang',
        'src/ui/Gdi.wang', 'src/ui/TextField.wang', 'src/ui/TextFieldView.wang',
        'src/graphics/GpuScene.wang', 'src/editor/Desktop.wang',
        'src/tools/TweenPreviewCli.wang', 'tests/Desktop.test.wang',
        'tests/GpuScene.test.wang', 'tests/TextFieldView.test.wang'
    )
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
