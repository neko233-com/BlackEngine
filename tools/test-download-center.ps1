#requires -Version 7.7
# The harness runs on the maintainer host. Every consumer operation starts
# the installed Wang executable directly with no PowerShell on its search path.
param([Parameter(Mandatory)][string]$Engine,[Parameter(Mandatory)][string]$Mirror,[switch]$Build)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/wang.ps1"
$Engine=(Get-Item -LiteralPath $Engine).FullName
$Mirror=(Get-Item -LiteralPath $Mirror).FullName
$be=Join-Path $Engine (Get-BeExecutableName be)
$target=Get-BeHostTriple
$pin=(Get-Content -LiteralPath "$Engine/editor/wang-release.json" -Raw|ConvertFrom-Json -AsHashtable).assets[$target]
$lease=New-BeRunCache
$before=@{}
foreach($key in 'PATH','BLACKENGINE_MIRROR','BLACKENGINE_OFFLINE','BLACKENGINE_RUNTIME_ROOT','BLACKENGINE_ANDROID_ROOT'){
    $before[$key]=[Environment]::GetEnvironmentVariable($key)
}
function Invoke-Center([string[]]$Tokens,[switch]$Refuse) {
    $response=& $be @Tokens
    if (($LASTEXITCODE -eq 0) -eq [bool]$Refuse) {throw "$Tokens unexpected exit: $response"}
    $r=$response |ConvertFrom-Json
    if ($r.ok -eq [bool]$Refuse){throw "$Tokens unexpected status: $response"}
    $r
}
try {
    $base=$lease.FullName
    $env:BLACKENGINE_RUNTIME_ROOT="$base/Private Tools"
    $env:BLACKENGINE_OFFLINE='1'
    $env:BLACKENGINE_MIRROR=$Mirror
    $env:BLACKENGINE_ANDROID_ROOT=$null
    $env:PATH=if($IsWindows){"$env:SystemRoot\System32"}else{'/usr/bin:/bin:/usr/sbin:/sbin'}
    if(Get-Command pwsh -CommandType Application -ErrorAction SilentlyContinue){throw 'Expected a consumer PATH without pwsh'}
    $beforeHash=(Get-FileHash "$Engine/distribution.json").Hash
    Push-Location $base
    try{
        $first=Invoke-Center @('download','list')
        if($first.components.Count -ne 11 -or (Test-Path $env:BLACKENGINE_RUNTIME_ROOT)){throw 'Cold status must be read only'}
        $null=Invoke-Center @('download','install','android-sdk') -Refuse
        $null=Invoke-Center @('download','install','../wang') -Refuse
        $partial=Invoke-Center @('download','install','wang','android','--mirror',$Mirror) -Refuse
        if(!$partial.components[0].ready -or $partial.components[1].ready){throw 'Independent download result lost'}
        $bad=[IO.Directory]::CreateDirectory("$base/damaged").FullName
        [IO.File]::WriteAllText("$bad/$($pin.archive)",'wrong')
        $failed=Invoke-Center @('download','reinstall','wang','--mirror',$bad) -Refuse
        if(!$failed.components[0].ready -or $failed.components[0].error -notmatch 'mismatch'){throw 'Reinstall did not preserve working Wang'}
        $repaired=Invoke-Center @('download','reinstall','wang')
        if(!$repaired.components[0].managed){throw 'Managed receipt missing'}
        $other=[IO.Directory]::CreateDirectory("$env:BLACKENGINE_RUNTIME_ROOT/host/xcodegen-2.49.1").FullName
        [IO.File]::WriteAllText("$other/keep",'user files')
        $null=Invoke-Center @('download','uninstall','xcodegen') -Refuse
        if(!(Test-Path "$other/keep")){throw 'Unowned directory changed'}
        $removed=Invoke-Center @('download','uninstall','wang')
        if($removed.components[0].ready -or (Test-Path $repaired.components[0].path)){throw 'Uninstall failed'}
        if($Build){
            $null=Invoke-Center @('new','First Game')
            $project="$base/First Game"
            $identity=(Get-FileHash "$project/player.settings.json").Hash
            $null=Invoke-Center @('check',$project)
            $game=Invoke-Center @('build',$project,"$base/Game output")
            if($IsMacOS){
                $binary="$($game.output)/BlackEngine.app/Contents/MacOS/BlackEngine"
                if(!([IO.File]::GetUnixFileMode($binary) -band [IO.UnixFileMode]::UserExecute)){throw 'Player is not executable'}
                & /usr/bin/codesign --verify --deep --strict "$($game.output)/BlackEngine.app"
                if($LASTEXITCODE){throw 'Player verification failed'}
            }elseif(!(Test-Path "$($game.output)/BlackEngine.exe")){throw 'Missing Windows executable'}
            if((Get-FileHash "$project/player.settings.json").Hash -ne $identity){throw 'Build changed project identity'}
        }
        if((Get-FileHash "$Engine/distribution.json").Hash -ne $beforeHash){throw 'Installation changed'}
        [ordered]@{ok=$true;host=$target;components=$first.components.Count;pwshOnPath=$false;build=[bool]$Build;rollback=$true;removed=$true}|ConvertTo-Json -Compress
    }finally{Pop-Location}
}finally{
    foreach($key in $before.Keys){[Environment]::SetEnvironmentVariable($key,$before[$key])}
    Close-BeRunCache $lease
}
