#requires -Version 7.7
param([switch]$Render)
$ErrorActionPreference='Stop'
$engine=[IO.Path]::GetFullPath("$PSScriptRoot/../..")
. "$engine/scripts/guard.ps1"
. "$engine/tools/resolve-gui.ps1"
. "$engine/scripts/bmp.ps1"
$wang=Get-Wang
$gui=Get-BeGuiRoot
$editor="$engine/editor"
$oldProfile=$env:LOCALAPPDATA
$run=New-BeRunCache
try {
    $project=[IO.Directory]::CreateDirectory("$($run.FullName)/fixture").FullName
    foreach($name in 'src','assets','other'){[void][IO.Directory]::CreateDirectory("$project/$name")}
    [IO.File]::WriteAllText("$project/src/main.wang","// code QA fixture" + [char]13 + [char]10)
    [IO.File]::WriteAllText("$project/src/blank.wang",'')
    [IO.File]::WriteAllBytes("$project/src/invalid.wang",[byte[]]@(255,254,254))
    [IO.File]::WriteAllText("$project/other/main.wang",'// outside')
    [IO.File]::WriteAllText("$project/other/single.wang",'// outside')
    [IO.File]::WriteAllText("$project/src/oversize.wang",('x' * 262145))
    [void](New-Item -ItemType HardLink -Path "$project/src/alias.wang" -Target "$project/other/main.wang")
    [void](New-Item -ItemType SymbolicLink -Path "$project/src/linked" -Target "$project/other")
    Copy-Item -LiteralPath "$engine/templates/gameplay.wang.in" -Destination "$project/src/gameplay.wang"
    Push-Location -LiteralPath $editor
    try {
        $build=Invoke-BeBuildBin -Wang $wang -Entry 'tests/CodeProbe.wang' -Root $editor -LockedEditor -RequireOwnership -OutDir "$($run.FullName)/bin" -TimeoutSeconds 420 -SlotWaitSeconds 30 -ExtraArgs @('--backend','native','--no-plugins')
    } finally {Pop-Location}
    $mode='check'
    if($Render){
        $mode='render'
        $env:LOCALAPPDATA=[IO.Directory]::CreateDirectory("$($run.FullName)/profile").FullName
        & "$engine/tools/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project "$project/demo3d" | Out-Null
        $fonts=[IO.Directory]::CreateDirectory("$($build.Exe.DirectoryName)/fonts")
        Copy-Item -LiteralPath "$gui/fonts/private/NotoSansSC-Regular.ttf" -Destination $fonts.FullName
    }
    Push-Location -LiteralPath $project
    try { Invoke-BeProcess $build.Exe.FullName @($project,$mode,$engine) 90 -SlotWaitSeconds 30 }
    finally {Pop-Location}
    if($Render){
        $shots=[IO.Directory]::CreateDirectory("$engine/build/shots")
        foreach($name in 'window','engine','wang','compact'){
            $bmp="$project/$name.bmp"
            $frame=Read-BeBmpInfo $bmp
            if($frame.Width -lt 800 -or $frame.Height -lt 500 -or (Get-BeBmpSampleColors $frame 11) -lt 16){throw "Incomplete capture $name"}
            $png="$($shots.FullName)/editor-code-$name.png"
            if(!(Convert-BeBmpToPng $bmp $png)){throw "PNG conversion failed for $name"}
            $png
        }
    }
} finally {
    $env:LOCALAPPDATA=$oldProfile
    $src="$($run.FullName)/fixture/src"
    if([IO.Directory]::Exists("$src/linked")){[IO.Directory]::Delete("$src/linked")}
    [IO.File]::Delete("$src/alias.wang")
    Close-BeRunCache $run
}
