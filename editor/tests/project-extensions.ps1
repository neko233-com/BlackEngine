#requires -Version 7.7
param([switch]$Methods,[switch]$Direct)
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
$evidence=[IO.Directory]::CreateDirectory("$engine/build/shots/project-extensions-$([guid]::NewGuid().ToString('N'))").FullName
try {
    $project="$($run.FullName)/demo3d"
    $env:LOCALAPPDATA=[IO.Directory]::CreateDirectory("$($run.FullName)/profile").FullName
    @('[Workspace]','Language=zh-CN','Typeface=BlackEngine Sans') | Set-Content -LiteralPath "$env:LOCALAPPDATA/BlackEngine-Editor.ini"
    & "$engine/tools/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $project | Out-Null
    [IO.File]::WriteAllText("$project/.extensions-qa",'test')
    if($Methods){[IO.File]::WriteAllText("$project/.methods-qa",'test')}
    [IO.File]::WriteAllBytes("$project/assets/Sound.amp",[byte[]](0..95 | ForEach-Object {16+230*[math]::Abs([math]::Sin($_/5.0)*[math]::Cos($_/13.0))}))
    $hash=Get-FileHash -LiteralPath "$project/assets/main.scene","$project/game.settings.json","$project/player.settings.json","$project/blackengine.project.json"
    Push-Location -LiteralPath $editor
    try {
        $entry='tests/ProjectExtensionsProbe.wang'
        Invoke-BeProcess $wang @('check',$entry,'--ownership') 180 -SlotWaitSeconds 30
        $build=Invoke-BeBuildBin -Wang $wang -Entry $entry -Root $editor -LockedEditor -RequireOwnership -OutDir "$($run.FullName)/bin" -TimeoutSeconds 420 -SlotWaitSeconds 30 -ExtraArgs @('--backend','native','--no-plugins')
    } finally {Pop-Location}
    $fonts=[IO.Directory]::CreateDirectory("$($build.Exe.DirectoryName)/fonts")
    Copy-Item -LiteralPath "$gui/fonts/private/NotoSansSC-Regular.ttf" -Destination $fonts.FullName
    Push-Location -LiteralPath $project
    try {Invoke-BeProcess $build.Exe.FullName @($project,$engine) 200 -SlotWaitSeconds 30 -EditorShell:(!$Direct) | Tee-Object -FilePath "$evidence/session.log"}
    finally {Pop-Location}
    foreach($f in $hash){if((Get-FileHash -LiteralPath $f.Path).Hash -ne $f.Hash){throw "Unexpected write to $($f.Path)"}}
    $shots='create','trust','active','inspector','modules','settings','conditional','preview','reloaded','renamed','error'
    if($Methods){$shots='methods','changed','reset','hidden','method-settings','method-condition','new-method'}
    foreach($name in $shots){
        $bmp="$project/$name.bmp"
        $frame=Read-BeBmpInfo $bmp
        if($frame.Width -lt 1110 -or $frame.Height -lt 683 -or (Get-BeBmpSampleColors $frame 13) -lt 16){throw "Incomplete capture $name"}
        if(!(Convert-BeBmpToPng $bmp "$evidence/$name.png")){throw "PNG conversion failed for $name"}
    }
    $movie=Get-ChildItem -LiteralPath "$env:LOCALAPPDATA/BlackEngine/Editor/Recordings" -Filter 'Editor-*.mp4' -File
    if(!$movie -or $movie.Length -lt 1024){throw 'Missing extension demonstration recording'}
    $name=if($Methods){'MethodCallbacks'}else{'WangExtensions'}
    Copy-Item -LiteralPath $movie.FullName -Destination "$evidence/$name.mp4"
    if (@(Get-ChildItem "$project/Editor" -Filter '.be-*.wang' -Force).Count -ne 0){throw 'Generated callback bridge leaked into project'}
    $evidence
} finally {
    $env:LOCALAPPDATA=$previous
    Close-BeRunCache $run
}
