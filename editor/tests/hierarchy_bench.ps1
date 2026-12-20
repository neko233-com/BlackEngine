#requires -Version 7.7
# The test entry imports the pinned GUI only for Search. It never opens an HWND.
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/../tools/resolve-compiler.ps1"
. "$PSScriptRoot/../../tools/resolve-gui.ps1"
$wang=Resolve-EditorCompiler
$null=Get-BeGuiRoot
$timer=[Diagnostics.Stopwatch]::StartNew()
$run=New-BeRunCache
Push-Location -LiteralPath "$PSScriptRoot/.."
try {
    $null=Invoke-BeBuildBin -Wang $wang -Entry 'tests/HierarchyBench.wang' -OutDir $run.FullName -Root (Split-Path $PSScriptRoot) -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 180
    $raw=Invoke-BeProcess "$($run.FullName)/BlackEngine-Editor.exe" @() 120 -SlotWaitSeconds 30
    $results=[ordered]@{scope='hierarchy';backend='native';rows=4096;rounds=5}
    $samples=@{focus=@();search=@();fold=@()}
    foreach($line in $raw){
        if($line -match '^setup (\d+) (\d+)$'){
            $results.bindUs=[long]$Matches[1];$results.coldSearchUs=[long]$Matches[2]
        }elseif($line -match '^(focus|search|fold) (\d+) (\d+) (\d+)$'){
            $samples[$Matches[1]]+=[pscustomobject]@{before=[long]$Matches[2];after=[long]$Matches[3];checksum=$Matches[4]}
        }else{throw "Unexpected benchmark output. $line"}
    }
    if(!$results.Contains('bindUs')){throw 'Missing setup timing'}
    foreach($name in 'focus','search','fold'){
        $batch=$samples[$name]
        if($batch.Count -ne 5 -or @($batch.checksum | Sort-Object -Unique).Count -ne 1){throw "Invalid $name samples"}
        $before=($batch.before | Sort-Object)[2]
        $after=($batch.after | Sort-Object)[2]
        $results[$name]=[ordered]@{beforeUs=$before;afterUs=$after;checksum=$batch[0].checksum}
    }
    $results.ms=$timer.ElapsedMilliseconds
    $results | ConvertTo-Json -Compress
} finally {Pop-Location;Close-BeRunCache $run}
