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
    $null=Invoke-BeBuildBin -Wang $compiler -Entry 'tests/BrowserScale.wang' -OutDir "$out/bin" -Root (Split-Path $PSScriptRoot) -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300
    $proj="$out/临时项目"
    [void][IO.Directory]::CreateDirectory("$proj/assets")
    for($i=3999;$i -ge 0;$i--){
        $ext=if($i%4 -eq 0){'wang'}else{'json'}
        [IO.File]::WriteAllText(("$proj/assets/asset-{0:0000}.$ext" -f $i),'1')
    }
    $lines=Invoke-BeProcess "$out/bin/BlackEngine-Editor.exe" @($proj) 120 -SlotWaitSeconds 30
    if(($lines -join ' ') -notmatch '^browser_ms (\d+) (\d+) (\d+) (\d+) (\d+)$'){throw "Missing browser counters: $lines"}
    [ordered]@{
        scope='browser';files=4000;openMs=[long]$Matches[1];scanMs=[long]$Matches[2]
        filters64Ms=[long]$Matches[3];pageDown6400Ms=[long]$Matches[4];scanTicks=[long]$Matches[5]
    } | ConvertTo-Json -Compress
} finally {
    Pop-Location
    Close-BeRunCache $run
}
