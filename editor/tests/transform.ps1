#requires -Version 7.7
$ErrorActionPreference='Stop'
$engine=[IO.Path]::GetFullPath("$PSScriptRoot/../..")
. "$engine/scripts/guard.ps1"
. "$engine/tools/resolve-gui.ps1"
. "$engine/scripts/bmp.ps1"
. "$engine/editor/tools/resolve-compiler.ps1"
$wang=Resolve-EditorCompiler
$gui=Get-BeGuiRoot
$editor="$engine/editor"
$previous=$env:LOCALAPPDATA
$run=New-BeRunCache
try {
    $project="$($run.FullName)/demo3d"
    $env:LOCALAPPDATA=[IO.Directory]::CreateDirectory("$($run.FullName)/profile").FullName
    @('[Workspace]','Language=zh-CN','Typeface=BlackEngine Sans') | Set-Content -LiteralPath "$env:LOCALAPPDATA/BlackEngine-Editor.ini"
    & "$engine/tools/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $project | Out-Null
    [IO.File]::WriteAllText("$project/.transform-qa","test")
    Push-Location -LiteralPath $editor
    try {
        Invoke-BeProcess $wang @('check','tests/TransformProbe.wang','--ownership') 180 -SlotWaitSeconds 30
        $build=Invoke-BeBuildBin -Wang $wang -Entry 'tests/TransformProbe.wang' -Root $editor -LockedEditor -RequireOwnership -OutDir "$($run.FullName)/bin" -TimeoutSeconds 420 -SlotWaitSeconds 30 -ExtraArgs @('--backend','native','--no-plugins')
    } finally {Pop-Location}
    $fonts=[IO.Directory]::CreateDirectory("$($build.Exe.DirectoryName)/fonts")
    Copy-Item -LiteralPath "$gui/fonts/private/NotoSansSC-Regular.ttf" -Destination $fonts.FullName
    Push-Location -LiteralPath $project
    try {Invoke-BeProcess $build.Exe.FullName @($project,$engine) 90 -SlotWaitSeconds 30}
    finally {Pop-Location}
    $evidence=[IO.Directory]::CreateDirectory("$engine/build/shots/transform-$([guid]::NewGuid().ToString('N'))").FullName
    foreach($name in 'base','drag','uniform','rotated'){
        $bmp="$project/$name.bmp"
        $frame=Read-BeBmpInfo $bmp
        if($frame.Width -lt 1110 -or $frame.Height -lt 683){throw "Incomplete capture $name"}
        if(!(Convert-BeBmpToPng $bmp "$evidence/$name.png")){throw "PNG conversion failed for $name"}
        if($name -eq 'uniform'){
            $flat=$frame
            $redPixels=0
            for($y=165;$y -lt [Math]::Min($frame.Height,450);$y+=2){
                for($x=$frame.Width-140;$x -lt $frame.Width-52;$x+=2){
                    if((Get-BeBmpPixel $frame $x $y) -in 0xbf3341,0xda3b49){$redPixels++}
                }
            }
            if($redPixels -lt 96){throw "Missing red Remove button in Material header ($redPixels samples)"}
        }
    }
    $changed=0
    for($y=130;$y -lt $frame.Height-50;$y+=4){
        for($x=10;$x -lt $frame.Width*0.38;$x+=4){
            if((Get-BeBmpPixel $flat $x $y) -ne (Get-BeBmpPixel $frame $x $y)){$changed++}
        }
    }
    if($changed -lt 50){throw "Rotation did not change the rendered geometry"}
    & "$engine/tools/cook-scene.ps1" -Scene "$project/assets/main.scene" -OutFile "$($run.FullName)/changed.bemesh"
    $movie=Get-ChildItem -LiteralPath "$env:LOCALAPPDATA/BlackEngine/Editor/Recordings" -Filter 'Editor-*.mp4' -File
    if(!$movie -or $movie.Length -lt 1024){throw 'Missing Transform teaching clip'}
    Copy-Item -LiteralPath $movie.FullName -Destination "$evidence/Transform.mp4"
    "Viewport changed samples=$changed"
    $evidence
} finally {
    $env:LOCALAPPDATA=$previous
    Close-BeRunCache $run
}
