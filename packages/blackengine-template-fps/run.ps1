#requires -Version 7.7
[CmdletBinding()]
param(
    [ValidateSet('play','smoke','verify')][string]$Mode = 'play'
)
$ErrorActionPreference = 'Stop'
$engineRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
. (Join-Path $engineRoot 'scripts/guard.ps1')
$wang = Get-Wang

if ($Mode -eq 'verify') {
    $suites = @(
        @{ Root = $PSScriptRoot; Test = 'tests/Fps.test.wang' },
        @{ Root = (Join-Path $PSScriptRoot 'window'); Test = 'tests/Locale.test.wang' },
        @{ Root = (Join-Path $engineRoot 'packages/blackengine-template-slg'); Test = 'tests/Strategy.test.wang' },
        @{ Root = (Join-Path $engineRoot 'packages/blackengine-template-simulationmanagement'); Test = 'tests/Settlement.test.wang' }
    )
    foreach ($suite in $suites) {
        Push-Location $suite.Root
        try {
            Invoke-BeProcess $wang @('test',$suite.Test) 180 -SlotWaitSeconds 30
            Invoke-BeProcess $wang @('test','--native',$suite.Test) 240 -SlotWaitSeconds 30
            Invoke-BeProcess $wang @('check','src/main.wang') 180 -SlotWaitSeconds 30
        } finally { Pop-Location }
    }
}

$window = Join-Path $PSScriptRoot 'window'
$shots = Join-Path $window 'build/shots'
[void][IO.Directory]::CreateDirectory($shots)
Push-Location $window
try {
    if ($Mode -ne 'verify') { Invoke-BeProcess $wang @('check','src/main.wang') 180 -SlotWaitSeconds 30 }
    Invoke-BeProcess $wang @('build-bin','src/main.wang','--backend','native','--no-plugins','-o','build/bin') 300 -SlotWaitSeconds 30
    if ($Mode -eq 'verify') { return }
    $extension = if ($IsWindows) { '.exe' } else { '' }
    $binary = Join-Path $window "build/bin/blackengine-template-fps-window$extension"
    $argv = @()
    $timeout = 3600
    if ($Mode -eq 'smoke') { $argv = @('--smoke'); $timeout = 90 }
    Invoke-BeProcess $binary $argv $timeout -SlotWaitSeconds 30
    if ($Mode -eq 'smoke') { & "$window/tests/CheckGi.ps1" -Shots $shots }
    if ($Mode -eq 'smoke' -and $IsMacOS) {
        $sips = Get-Command sips -ErrorAction SilentlyContinue
        if ($sips) {
            foreach ($shot in "fps-window","fps-aim","fps-intel","fps-turn","fps-throw","fps-flight","fps-blast","fps-fire","fps-split","fps-materials",
                "fps-gi-split","fps-indirect","fps-reflections","fps-direct","fps-gi","fps-lamp-off","fps-indirect-off","fps-lamp-restored","fps-reflections-clear") {
                & $sips.Source -s format png "build/shots/$shot.bmp" --out "build/shots/$shot.png" | Out-Null
                if ($LASTEXITCODE) { throw "PNG conversion failed for $shot" }
            }
        }
    }
} finally { Pop-Location }
