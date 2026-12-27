#requires -Version 7.7
param([string]$Wang=$env:WANG_EXE)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../tools/resolve-compiler.ps1"
. "$PSScriptRoot/../../tools/resolve-gui.ps1"
$compiler=Resolve-EditorCompiler $Wang
$root=[IO.Path]::GetFullPath("$PSScriptRoot/..")
$null=Get-BeGuiRoot $root
$run=New-BeRunCache
Push-Location $root
try {
    $out=$run.FullName
    $build=Invoke-BeBuildBin -Wang $compiler -Entry 'tests/BrowserScale.wang' -OutDir "$out/bin" -Root $root -LockedEditor -RequireOwnership -SlotWaitSeconds 30 -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300
    $proj="$out/临时项目"
    [void][IO.Directory]::CreateDirectory("$proj/assets")
    for($i=3999;$i -ge 0;$i--){
        $ext=if($i%4 -eq 0){'wang'}else{'json'}
        [IO.File]::WriteAllText(("$proj/assets/asset-{0:0000}.$ext" -f $i),'1')
    }
    $mixed="$out/mixed"
    foreach($n in 80..1){
        [void][IO.Directory]::CreateDirectory("$mixed/assets/Pack$n")
        [IO.File]::WriteAllText("$mixed/assets/00-Pack$n.txt",'1')
    }
    foreach($n in 75..1){[IO.File]::WriteAllText("$mixed/assets/Pack1/nested$n.txt",'2')}
    $lines=[Collections.Generic.List[string]]::new()
    try {Invoke-BeProcess $build.Exe.FullName @($proj,$mixed) 120 -SlotWaitSeconds 30 | ForEach-Object {$lines.Add([string]$_)}}
    catch { $lines | Write-Output; throw }
    if($lines[-1] -notmatch '^browser_ms (\d+) (\d+) (\d+) (\d+) (\d+)$'){throw "Missing browser counters: $lines"}
    [ordered]@{
        scope='browser';files=4000;openMs=[long]$Matches[1];scanMs=[long]$Matches[2]
        filters64Ms=[long]$Matches[3];pageDown6400Ms=[long]$Matches[4];scanTicks=[long]$Matches[5]
    } | ConvertTo-Json -Compress
} finally {
    Pop-Location
    Close-BeRunCache $run
}
