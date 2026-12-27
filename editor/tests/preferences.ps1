#requires -Version 7.7
param([switch]$Measure,[switch]$Extensions)
$ErrorActionPreference='Stop'
$engine=[IO.Path]::GetFullPath("$PSScriptRoot/../..")
. "$engine/scripts/guard.ps1"
. "$engine/tools/resolve-gui.ps1"
. "$engine/scripts/bmp.ps1"
$wang=Get-Wang
$gui=Get-BeGuiRoot
$editor="$engine/editor"
$previous=$env:LOCALAPPDATA
$run=New-BeRunCache
$evidence=[IO.Directory]::CreateDirectory("$engine/build/shots/preferences-$([guid]::NewGuid().ToString('N'))").FullName
try {
    $project="$($run.FullName)/demo3d"
    $env:LOCALAPPDATA=[IO.Directory]::CreateDirectory("$($run.FullName)/profile").FullName
    @('[Workspace]','Language=zh-CN','Typeface=BlackEngine Sans') | Set-Content -LiteralPath "$env:LOCALAPPDATA/BlackEngine-Editor.ini"
    & "$engine/tools/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $project | Out-Null
    [IO.File]::WriteAllText("$project/.preferences-qa",'test')
    [void][IO.Directory]::CreateDirectory("$project/assets/Studio")
    Copy-Item "$engine/assets/branding/default/icon-128.png" "$project/assets/Studio/Mark.png"
    Copy-Item "$engine/assets/sprites.png" "$project/assets/Studio/Hero.png"
    Copy-Item "$engine/assets/sprites-night.png" "$project/assets/Studio/Night.png"
    if(!$Extensions -and !$Measure){
        [void][IO.Directory]::CreateDirectory("$project/Editor/BuildTargets")
        Copy-Item -Recurse "$editor/examples/build-target" "$project/Editor/BuildTargets/scene-pack"
    }
    if($Extensions){
        [void][IO.Directory]::CreateDirectory("$project/Editor")
        [IO.File]::WriteAllText("$project/.preview-qa",'test')
        [IO.File]::WriteAllText("$project/assets/Studio/Lake.tide",'Header')
        $amps=[byte[]](0..95 | ForEach-Object { 12+220*[math]::Abs([math]::Sin($_/5.0)*[math]::Cos($_/13.0)) })
        [IO.File]::WriteAllBytes("$project/assets/Studio/Swells.amp",$amps)
        [IO.File]::WriteAllText("$project/assets/Map.wave","Depth  6.2 m`nQuarter moon`nLow tide")
        Copy-Item "$engine/assets/branding/default/icon-128.png" "$project/assets/Studio/Lake.tide.thumb.png"
        foreach($f in 'previews','editor-guide','toolbar'){
            Copy-Item "$editor/examples/inspector-preview/$f.beui" "$project/Editor/$f.beui" -Force
        }
    }
    $hash=Get-FileHash -LiteralPath "$project/assets/main.scene","$project/game.settings.json","$project/player.settings.json"
    Push-Location -LiteralPath $editor
    try {
        $entry=if($Measure){'tests/EditorFeel.wang'}else{'tests/PreferencesProbe.wang'}
        Invoke-BeProcess $wang @('check',$entry,'--ownership') 180 -SlotWaitSeconds 30
        $build=Invoke-BeBuildBin -Wang $wang -Entry $entry -Root $editor -LockedEditor -RequireOwnership -OutDir "$($run.FullName)/bin" -TimeoutSeconds 420 -SlotWaitSeconds 30 -ExtraArgs @('--backend','native','--no-plugins')
    } finally {Pop-Location}
    $fonts=[IO.Directory]::CreateDirectory("$($build.Exe.DirectoryName)/fonts")
    Copy-Item -LiteralPath "$gui/fonts/private/NotoSansSC-Regular.ttf" -Destination $fonts.FullName
    Push-Location -LiteralPath $project
    try {Invoke-BeProcess $build.Exe.FullName @($project,$engine) 200 -SlotWaitSeconds 30 -EditorShell | Tee-Object -FilePath "$evidence/session.log"}
    finally {Pop-Location}
    foreach($f in $hash){if((Get-FileHash -LiteralPath $f.Path).Hash -ne $f.Hash){throw "Unexpected write to $($f.Path)"}}
    if($Measure){
        $rows=Get-Content -LiteralPath "$evidence/session.log"
        foreach($case in 'workspace','preview','settings','query'){
            $timing=@($rows | ForEach-Object {if($_ -match "^measure $case (\d+)$"){[double]$Matches[1]/1000}} | Sort-Object)
            if($timing.Count -ne 12){throw "Incomplete benchmark for $case"}
            "$case medianMs=$([Math]::Round(($timing[5]+$timing[6])/2,2)) maxMs=$($timing[-1])"
        }
        $evidence
        return
    }
    $names='workspace','settings','search','icons','preview','custom','extensions','module','build','add-platform','target','post','keyboard'
    if($Extensions){$names='workspace','folded','rate','tour','guide','spotlight','file','sidecar','dropdown','orbit','model','native'}
    foreach($name in $names){
        $bmp="$project/$name.bmp"
        $frame=Read-BeBmpInfo $bmp
        if($frame.Width -lt 1110 -or $frame.Height -lt 683 -or (Get-BeBmpSampleColors $frame 13) -lt 16){throw "Incomplete capture $name"}
        if(!(Convert-BeBmpToPng $bmp "$evidence/$name.png")){throw "PNG conversion failed for $name"}
    }
    if($IsMacOS -or $IsWindows){
        $movie=Get-ChildItem -LiteralPath "$env:LOCALAPPDATA/BlackEngine/Editor/Recordings" -Filter 'Editor-*.mp4' -File
        if(!$movie -or $movie.Length -lt 1024){throw 'Missing project settings recording'}
        $caption=if($Extensions){'Extensions'}else{'Settings'}
        Copy-Item -LiteralPath $movie.FullName -Destination "$evidence/$caption.mp4"
    }
    $evidence
} finally {
    $env:LOCALAPPDATA=$previous
    Close-BeRunCache $run
}
