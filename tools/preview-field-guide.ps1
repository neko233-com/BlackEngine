#requires -Version 7.5
# Use a disposable project so a sample cannot change the caller's project.
param([switch]$Interactive)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/wang.ps1"
. "$PSScriptRoot/resolve-gui.ps1"
. "$PSScriptRoot/../scripts/bmp.ps1"
$root=Split-Path $PSScriptRoot
$run=New-BeRunCache
try{
    $demoRoot=$root
    $wang=Get-Wang
    if (Get-BeInstalledBundle) {
        $demoRoot="$($run.FullName)/source"
        & "$PSScriptRoot/demo-source.ps1" -Name field-guide -Action Stage -Destination $demoRoot
    }
    $guide="$demoRoot/packages/asset-library/examples/field-guide"
    if ($demoRoot -eq $root -and (Get-BeGuiRoot $guide) -ne (Get-BeGuiRoot "$root/packages/shader2d")){throw 'Different GUI versions'}
    $project="$($run.FullName)/island"
    $output="$($run.FullName)/bin"
    $null=& "$PSScriptRoot/templates.ps1" -Action Create -Project $project -Id demo2d -ScenePreset gameplay
    foreach($group in 'minimap','inventory'){
        $null=& "$PSScriptRoot/be.ps1" library import "$root/packages/ui-presets" $group $project
    }
    Push-Location $guide
    try {
        $null=Invoke-BeBuildBin -Wang $wang -Entry 'src/main.wang' -OutDir $output -Root $guide -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 180
    } finally {Pop-Location}
    Push-Location $project
    try{
        $exe=Get-BeExecutableName 'FieldGuide'
        if($Interactive){Invoke-BeProcess "$output/$exe" @() 28800 -SlotWaitSeconds 30;return}
        $log=Invoke-BeProcess "$output/$exe" @("$output/map.bmp") 90 -SlotWaitSeconds 30
    }finally{Pop-Location}
    $frame=Read-BeBmpInfo "$output/map.bmp"
    if((Get-BeBmpPixel $frame 512 110) -ne 0xffca73){throw 'Missing selected cell'}
    $terrain=[Collections.Generic.HashSet[int]]::new()
    for($x=24;$x -lt 472;$x+=7){
        for($y=72;$y -lt 520;$y+=7){[void]$terrain.Add((Get-BeBmpPixel $frame $x $y))}
    }
    if($terrain.Count -lt 12){throw 'Terrain not visible'}
    $dir=[IO.Directory]::CreateDirectory("$root/build/shots/ui-presets").FullName
    $png="$dir/guide.png"
    if (!(Convert-BeBmpToPng "$output/map.bmp" $png)) { $png="$dir/guide.bmp"; Copy-Item -LiteralPath "$output/map.bmp" -Destination $png -Force }
    [ordered]@{ok=$true;gpu="$log";colors=$terrain.Count;png=$png}|ConvertTo-Json -Compress
}finally{Close-BeRunCache $run}
