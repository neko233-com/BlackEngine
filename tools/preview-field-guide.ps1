#requires -Version 7.5
# Use a disposable project so a sample cannot change the caller's project.
param([switch]$Interactive)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/wang.ps1"
. "$PSScriptRoot/resolve-gui.ps1"
$root=Split-Path $PSScriptRoot
$guide="$root/packages/asset-library/examples/field-guide"
if((Get-BeGuiRoot $guide) -ne (Get-BeGuiRoot "$root/packages/shader2d")){throw 'Different GUI versions'}
$wang=Get-Wang
$run=New-BeRunCache
try{
    $project="$($run.FullName)/island"
    $output="$($run.FullName)/bin"
    $null=& "$PSScriptRoot/templates.ps1" -Action Create -Project $project -Id demo2d -ScenePreset gameplay
    foreach($group in 'minimap','inventory'){
        $null=& "$PSScriptRoot/be.ps1" library import "$root/packages/ui-presets" $group $project
    }
    Push-Location $guide
    try {
        $null=Invoke-BeProcess $wang @('build-bin','src/main.wang','--backend','native','--no-plugins','-o',$output) 180 -SlotWaitSeconds 30
    } finally {Pop-Location}
    Push-Location $project
    try{
        if($Interactive){Invoke-BeProcess "$output/FieldGuide.exe" @() 28800 -SlotWaitSeconds 30;return}
        $log=Invoke-BeProcess "$output/FieldGuide.exe" @("$output/map.bmp") 90 -SlotWaitSeconds 30
    }finally{Pop-Location}
    Add-Type -AssemblyName System.Drawing
    $frame=[Drawing.Bitmap]::new("$output/map.bmp")
    try{
        if(($frame.GetPixel(512,110).ToArgb() -band 0xffffff) -ne 0xffca73){throw 'Missing selected cell'}
        $terrain=[Collections.Generic.HashSet[int]]::new()
        for($x=24;$x -lt 472;$x+=7){
            for($y=72;$y -lt 520;$y+=7){[void]$terrain.Add($frame.GetPixel($x,$y).ToArgb())}
        }
        if($terrain.Count -lt 12){throw 'Terrain not visible'}
        $dir=[IO.Directory]::CreateDirectory("$root/build/shots/ui-presets").FullName
        $frame.Save("$dir/guide.png",[Drawing.Imaging.ImageFormat]::Png)
        [ordered]@{ok=$true;gpu="$log";colors=$terrain.Count;png="$dir/guide.png"}|ConvertTo-Json -Compress
    }finally{$frame.Dispose()}
}finally{Close-BeRunCache $run}
