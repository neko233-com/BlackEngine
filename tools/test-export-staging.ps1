#requires -Version 7.5
# Exercise failure paths without a compiler, signing, device or network.
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/export-staging.ps1"
$work=[IO.Directory]::CreateDirectory("$PSScriptRoot/../build/export-guards/$([guid]::NewGuid().ToString('N'))").FullName
$game="$work/Test"
$null=& "$PSScriptRoot/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $game
$previous=[IO.Directory]::CreateDirectory("$game/build/apk-00000000000000000000000000000000").FullName
[IO.File]::WriteAllText("$previous/control",'old')
function Reject([string]$Expected,[scriptblock]$Attempt) {
    $reason=''
    try { $null=& $Attempt } catch { $reason=$_.Exception.Message }
    if (!$reason.Contains($Expected)) { throw "Expected '$Expected', received '$reason'" }
    if ([IO.File]::ReadAllText("$previous/control") -cne 'old' -or
        @(Get-ChildItem -LiteralPath "$game/build" -Force).Count -ne 1) {
        throw 'Failed export affected the previous build or left partial files'
    }
}
Reject 'compiler fault' {
    Invoke-LocalExport $game apk {
        [IO.File]::WriteAllText("$stage/partial",'incomplete')
        throw 'compiler fault'
    }
}
Reject 'Expected one build report' { Invoke-LocalExport $game ios { 'stray line'; '{}' } }
Reject 'changed during aab export' {
    Invoke-LocalExport $game aab {
        [IO.File]::WriteAllText("$stage/partial",'incomplete')
        [IO.File]::WriteAllText("$Project/assets/post.json",'{"format":"be.post/1","enabled":false,"tonemap":false,"brightness":0,"contrast":256,"saturation":128,"vignette_strength":0,"vignette_radius":0,"bloom_threshold":0,"bloom_strength":0}')
        '{}'
    }
}
[IO.File]::WriteAllText("$game/assets/post.json",'{}')
foreach ($format in 'ios','apk','aab') {
    Reject 'Invalid assets/post.json' { & "$PSScriptRoot/export-mobile.ps1" -Project $game -Format $format }
}
[IO.File]::Delete("$game/assets/post.json")
if ($IsWindows) {
    $target=[IO.Directory]::CreateDirectory("$work/other").FullName
    $link=New-Item -ItemType Junction -Path "$game/src/linked" -Target $target
    try {
        Reject 'Linked apk export input' { Invoke-LocalExport $game apk { throw 'unexpected compiler' } }
    } finally { [IO.Directory]::Delete($link.FullName) }
}
"Local export guards PASS: $work"
