#requires -Version 7.7
# Only invalid directories reach the interactive branch. All valid projects
# are inspected by the shared native command before gui.window is reachable.
$ErrorActionPreference='Stop'
if (!$IsMacOS -and !$IsLinux) {throw 'This probe requires a POSIX development host'}
$engine=[IO.Path]::GetFullPath("$PSScriptRoot/../..")
. "$engine/scripts/guard.ps1"
if (Get-BeInstalledApp 'editor') {throw 'Use a source checkout without an installed bundle'}
$be="$engine/tools/be.ps1"
$run=New-BeRunCache
$previous=$env:BLACKENGINE_PROJECT
try {
    $empty=[IO.Directory]::CreateDirectory("$($run.FullName)/空 目录").FullName
    $env:BLACKENGINE_PROJECT=$empty
    $errorMessage=''
    try { & $be editor $empty } catch { $errorMessage=$_.Exception.Message }
    if ($errorMessage -cnotmatch 'A regular BlackEngine project is required') {
        throw "Explicit project did not reach manifest validation. $errorMessage"
    }
    $errorMessage=''
    try { & $be editor } catch { $errorMessage=$_.Exception.Message }
    if ($errorMessage -cnotmatch 'explicit project directory') {
        throw "Implicit project was not rejected. $errorMessage"
    }
    $project="$($run.FullName)/测试工程 和 空格"
    $null=& "$engine/tools/templates.ps1" -Action Create -Id demo2d -ScenePreset gameplay -Project $project
    $settings=Join-Path $project 'game.settings.json'
    $initial=(Get-FileHash -LiteralPath $settings).Hash
    $expected=[IO.File]::ReadAllText($settings)|ConvertFrom-Json
    $result=& $be editor inspect $project game | ConvertFrom-Json
    if($result.file -cne 'game.settings.json' -or !$result.revision -or
       $result.value.title -cne $expected.title -or $result.value.width -ne $expected.width -or
       (Get-FileHash -LiteralPath $settings).Hash -cne $initial){
        throw 'The native editor did not read the selected game settings intact'
    }
    # Exercise the outer pwsh process as an agent would. Both the JSON and
    # the revision-conflict exit code have to survive the native process guard.
    $shell=(Get-Process -Id $PID).Path
    $PSNativeCommandUseErrorActionPreference=$false
    $lines=@(& $shell -NoProfile -NonInteractive -File $be editor preview $project game --expect ('0'*64) --speed 4 2>&1)
    if ($LASTEXITCODE -ne 3 -or $lines.Count -ne 1 -or ($lines[0]|ConvertFrom-Json).error -cne 'Revision conflict') {
        throw "Agent expected one JSON conflict and exit 3, got $LASTEXITCODE with $($lines.Count) line(s)"
    }
    $lines=@(& $shell -NoProfile -NonInteractive -File $be editor preview $project game --expect $result.revision --bogus 4 2>&1)
    if ($LASTEXITCODE -ne 2 -or $lines.Count -ne 1 -or !($lines[0]|ConvertFrom-Json).error) {
        throw "Agent expected one validation error and exit 2, got $LASTEXITCODE with $($lines.Count) line(s)"
    }
    if ((Get-FileHash -LiteralPath $settings).Hash -cne $initial) {throw 'Rejected preview changed settings'}
    [ordered]@{ok=$true;headless=$true;file=$result.file;rejected=4;conflictExit=3;validationExit=2;settingsUnchanged=$true}|ConvertTo-Json -Compress
} finally {
    $env:BLACKENGINE_PROJECT=$previous
    Close-BeRunCache $run
}
