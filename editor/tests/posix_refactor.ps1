#requires -Version 7.7
param([switch]$Vm)
$ErrorActionPreference='Stop'
if (!$IsMacOS -and !$IsLinux) {throw 'This headless probe requires macOS or Linux'}
$engine=[IO.Path]::GetFullPath("$PSScriptRoot/../..")
. "$engine/scripts/guard.ps1"
$wang=Get-Wang
$run=New-BeRunCache
$previous=$env:BLACKENGINE_PWSH
Push-Location "$engine/editor"
try {
    $stage=$run.FullName
    $prefix=@()
    if($Vm){
        . "$engine/tools/resolve-gui.ps1"
        $null=Get-BeGuiRoot
        Invoke-BeProcess $wang @('check','tests/PosixRefactor.wang','--ownership') 90 -SlotWaitSeconds 30 |
            ForEach-Object { if($_ -notmatch '^(ok:|ownership: ok)'){Write-Host $_} }
        $probe=$wang
        $prefix=@('run','tests/PosixRefactor.wang','--')
    }else{
        $build=Invoke-BeBuildBin -Wang $wang -Entry 'tests/PosixRefactor.wang' -OutDir "$stage/bin" -Root $PWD.Path -LockedEditor -RequireOwnership -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 120 -SlotWaitSeconds 30
        $probe=$build.Exe.FullName
    }
    $project="$stage/原画 QA"
    $folder='assets/'+(('子目录 '+('a'*50)+'/')*5)
    $from=$folder+'旧 鲸.png'
    $to='assets/目录 02/新 鲸.png'
    $other='assets/冲突.png'
    [void][IO.Directory]::CreateDirectory("$project/$folder")
    [IO.File]::WriteAllText("$project/blackengine.project.json",(@{format='blackengine.project/1';preview=$from}|ConvertTo-Json -Compress))
    [IO.File]::WriteAllText("$project/$from",'original')
    [IO.File]::WriteAllText("$project/$other",'occupied')
    $null=& "$engine/tools/asset-guid.ps1" -Action ensure -Project $project
    $a=[IO.File]::ReadAllText("$project/$from.meta")
    $b=[IO.File]::ReadAllText("$project/$other.meta")
    [IO.File]::WriteAllText("$project/pwsh",'not executable')
    foreach($untrusted in @('', 'pwsh', "$project/pwsh")){
        $env:BLACKENGINE_PWSH=$untrusted
        $rejection=Invoke-BeProcess $probe ($prefix+@($engine,$stage,$folder,'untrusted')) 20 -SlotWaitSeconds 30
        if ($rejection -cne 'untrusted host refused'){throw 'Accepted untrusted pwsh'}
    }
    # The launcher must replace an inherited project-controlled path only in
    # the child process. Its parent keeps the deliberately invalid value.
    $env:BLACKENGINE_PWSH="$project/pwsh"
    $report=''
    try {
        Invoke-BeProcess $probe ($prefix+@($engine,$stage,$folder)) 45 -EditorShell -SlotWaitSeconds 30 | ForEach-Object { $report+=$_ }
    } catch {
        if($report){Write-Host $report}
        throw
    }
    if($env:BLACKENGINE_PWSH -cne "$project/pwsh" -or $report -cne 'POSIX refactor PASS' -or
       [IO.File]::ReadAllText("$project/$to") -cne 'original' -or [IO.File]::ReadAllText("$project/$to.meta") -cne $a -or
       [IO.File]::ReadAllText("$project/$other") -cne 'occupied' -or [IO.File]::ReadAllText("$project/$other.meta") -cne $b -or
       ([IO.File]::ReadAllText("$project/blackengine.project.json")|ConvertFrom-Json).preview -cne $to){
        throw 'Refactor content, GUID, collision or manifest mismatch'
    }
    $null=& "$engine/tools/asset-guid.ps1" -Action verify -Project $project
    [ordered]@{ok=$true;vm=[bool]$Vm;relativeUnits=$from.Length;rename=1;move=1;collision=1;verifiedGuids=2;untrusted=3;deferredClose=3}|ConvertTo-Json -Compress
} finally {
    Pop-Location
    $env:BLACKENGINE_PWSH=$previous
    Close-BeRunCache $run
}
