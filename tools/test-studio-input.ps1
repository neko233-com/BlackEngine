#requires -Version 7.7
# Native window, no desktop cursor, no user profile and no project data.
param([switch]$Interpreter)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=Split-Path $PSScriptRoot
. "$root/scripts/input-plan.ps1"

foreach ($line in "type`t🌏","tap`t1919`t1079","drag`t1`t2`t1919`t1079","key`tctrl+z","key`tshift+Home",
    "expect`tcaret`t48","expect`tcomposition`tnone","key`tF2","commit`t世界"){
    if (!(Test-BeInputLine $line)) { throw "Rejected instruction $line" }
}
foreach ($line in "type`t","type`ta`tb","tap`t1920`t1079","tap`t0`t0`t1`t2","drag`t1`t2","drag`t0`t0`t1`t1080",
    "drag`t1`t2`t-1`t2","key`tctrl+s","key`tctrl+v","key`tAlt+F4","expect`tanchor`t49","expect`tcaret`t01",
    "type`tA$([char]0x2028)B","capture`t../out.png","click`tmenu","expect`tunknown`t0",("type`t"+'🌍'*97)){
    if (Test-BeInputLine $line) { throw "Accepted invalid instruction $line" }
}
function Read-TempCase([string]$Body) {
    [IO.File]::WriteAllText("$base/case.tsv",$Body)
    Read-BeInputSteps "$base/case.tsv"
}
function Assert-Failure([string]$Body,[string]$Reason,[int]$Step) {
    $p=Read-TempCase $Body
    $r=Invoke-BeInputCase $p $exe "$base/negative-$Reason"
    if ($r.ok -or $r.reason -cne $Reason -or $r.failedStep -ne $Step -or !$r.trace[-1].Contains('imageSha256')) {
        throw "Missing failed-step evidence for $Reason"
    }
    if ($Reason -eq 'expectation_failed' -and $r.observed -cne '张三'){throw 'Lost Unicode observation'}
}
$run=New-BeRunCache
try {
    $base=$run.FullName
    foreach ($bad in "capture`n","expect`tpreset`tstudio","expect`tpreset`tstudio`n`ncapture",
        (("capture`n"*13)+"expect`tpreset`tstudio"),(("blur`n"*127)+"capture`nexpect`tpreset`tstudio")){
        $rejected=$false
        try { $null=Read-TempCase $bad } catch { $rejected=$true }
        if (!$rejected) { throw 'Invalid input plan accepted' }
    }
    $p=Read-BeInputSteps "$root/examples/input/search.steps.tsv"
    $exe=New-BeInputRunner "$base/bin"
    $r=Invoke-BeInputCase $p $exe "$base/positive"
    if (!$r.ok -or $r.checks -ne 25 -or $r.frames.Count -ne 6 -or $r.trace[0].events -ne 2 -or
        $r.trace[2].messages -lt 6 -or $r.trace[2].events -ne 5 -or $r.trace[10].preedit -cne '地图' -or
        $r.trace[39].scroll -lt 1 -or $r.trace[-1].preset -cne 'admin') {
        throw "Missing input evidence at $($r.failedStep) $($r.reason) $($r.observed)"
    }
    if ($Interpreter) {
        $path=(New-Item -ItemType Directory -Path "$base/vm").FullName
        [IO.File]::WriteAllText("$path/input-owner.txt",'BlackEngine Studio isolated input')
        [IO.File]::WriteAllText("$path/steps.tsv",$p.body)
        $wang=Get-Wang
        Push-Location $path
        try { Invoke-BeProcess $wang @('run',"$root/src/editor/desktop.wang",'--','input') 240 | Out-Null } finally { Pop-Location }
        $other=Get-Content "$path/result.json" -Raw | ConvertFrom-Json
        if (!$other.ok -or !$other.closed -or $other.checks -ne $r.checks -or $other.frames.Count -ne $r.frames.Count) {
            throw 'Incomplete interpreter evidence'
        }
        foreach ($name in $r.frames) {
            if ((Get-FileHash "$path/$name").Hash -cne (Get-FileHash "$base/positive/$name").Hash) { throw "Backend frame difference in $name" }
        }
        'PASS interpreter and native PNG hashes agree'
    }
    $hit=@($r.trace[10].hits | Where-Object action -eq search)[0]
    $x=$hit.x+7;$y=$hit.y+10
    $motion=Read-TempCase "tap`t$x`t$y`ntype`tAB世界`ndrag`t$x`t$y`t$($x+76)`t$y`nexpect`tanchor`t0`nexpect`tcaret`t4`ncommit`tX`ncapture`nexpect`tquery`tX"
    $drag=Invoke-BeInputCase $motion $exe "$base/motion"
    if (!$drag.ok -or $drag.trace[2].events -ne 3) {throw "Mouse selection failed $($drag.failedStep) $($drag.observed)"}
    Assert-Failure ("click`tsearch`ntype`t"+'🌍'*49+"`ncapture`nexpect`tfocus`tsearch") 'text_too_long' 2
    Assert-Failure "type`tA`ncapture`nexpect`tquery`tA" 'no_focus' 1
    Assert-Failure "tap`t0`t0`ncapture`nexpect`tfocus`tsearch" 'outside_field' 1
    Assert-Failure "click`tsearch`ntype`t张三`nexpect`tquery`t李四`ncapture" 'expectation_failed' 3
    "PASS $($r.steps) steps $($r.checks) assertions $($r.frames.Count) captures. Native pointer selection and four intentional failures."
} finally { Close-BeRunCache $run }
