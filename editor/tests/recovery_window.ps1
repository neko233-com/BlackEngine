#requires -Version 7.7
param([switch]$AllowForeground)
$ErrorActionPreference='Stop'
& "$PSScriptRoot/require-foreground.ps1" -AllowForeground:$AllowForeground
Set-StrictMode -Version Latest
. "$PSScriptRoot/../tools/resolve-compiler.ps1"
. "$PSScriptRoot/../../tools/resolve-gui.ps1"
$wang=Resolve-EditorCompiler
$fonts="$(Get-BeGuiRoot)/fonts/private"
$engine=(Get-Item "$PSScriptRoot/../..").FullName
$prev=$env:LOCALAPPDATA
$run=New-BeRunCache
$out=$run.FullName
$proj="$out/Temporary Studio"
$timer=[Diagnostics.Stopwatch]::StartNew()
Push-Location "$PSScriptRoot/.."
try {
    $null=& "$engine/tools/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $proj
    [IO.File]::WriteAllText("$proj/.editor-disposable",'yes')
    $paths=@("$proj/assets/main.scene","$proj/game.settings.json")
    $original=(Get-FileHash -LiteralPath $paths).Hash -join ','
    $null=Invoke-BeBuildBin -Wang $wang -Entry 'tests/RecoveryWindow.wang' -OutDir "$out/bin" -Root (Split-Path $PSScriptRoot) -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300
    $env:LOCALAPPDATA=[IO.Directory]::CreateDirectory("$out/local").FullName
    [void][IO.Directory]::CreateDirectory("$out/bin/fonts")
    foreach($face in (Get-Content "$fonts/manifest.json" -Raw | ConvertFrom-Json)){
        if($face.file -cnotin 'NotoSansSC-Regular.ttf','NotoSerifSC-Regular.ttf'){throw 'Unexpected font'}
        Copy-Item "$fonts/$($face.file)" "$out/bin/fonts"
        if((Get-FileHash "$out/bin/fonts/$($face.file)").Hash -cne $face.sha256){throw 'Font identity mismatch'}
    }
    foreach($phase in 'interrupt','restore'){
        $lines=Invoke-BeProcess "$out/bin/BlackEngine-Editor.exe" @($proj,$engine,$out,$phase) 90 -SlotWaitSeconds 30
        if($phase -eq 'restore' -and $lines -notcontains 'PASS recovery'){throw "Incomplete recovery. $lines"}
        if(((Get-FileHash -LiteralPath $paths).Hash -join ',') -cne $original){throw "Project changed during $phase"}
        if($phase -eq 'interrupt' -and @(Get-ChildItem "$out/local/BlackEngine/Editor/drafts" -Filter '*.bed').Count -ne 2){throw 'Missing snapshots'}
    }
    $image=[Drawing.Bitmap]::new("$out/recovered.bmp")
    try {
        $colors=[Collections.Generic.HashSet[int]]::new()
        for($y=0;$y -lt $image.Height;$y+=24){
            for($x=0;$x -lt $image.Width;$x+=24){[void]$colors.Add($image.GetPixel($x,$y).ToArgb())}
        }
        if($colors.Count -lt 20){throw 'Empty recovery capture'}
        $shots=[IO.Directory]::CreateDirectory("$engine/build/shots").FullName
        $image.Save("$shots/editor-recovery.png",[Drawing.Imaging.ImageFormat]::Png)
        @{ok=$true;processes=2;documents=2;colors=$colors.Count;ms=$timer.ElapsedMilliseconds} | ConvertTo-Json -Compress
    } finally {$image.Dispose()}
} finally {$env:LOCALAPPDATA=$prev;Pop-Location;Close-BeRunCache $run}
