#requires -Version 7.7
param([ValidateRange(512,16000)][int]$Files=512,[ValidateRange(64,16000)][int]$Images=192)
$ErrorActionPreference='Stop'
if ($Images -gt $Files) {throw 'Images must fit in the folder'}
$root=Split-Path (Split-Path $PSScriptRoot)
. "$root/scripts/guard.ps1"
. "$root/scripts/bmp.ps1"
. "$root/tools/resolve-gui.ps1"
$run=New-BeRunCache
try {
    $game=[IO.Directory]::CreateDirectory("$($run.FullName)/game").FullName
    [IO.File]::WriteAllText("$game/.editor-disposable","QA")
    [void][IO.Directory]::CreateDirectory("$game/assets")
    for($i=0;$i -lt $Files;$i++){
        if($i -lt $Images){
            $icon=if($i%64 -eq 63){'icon-512.png'}else{'icon-64.png'}
            [IO.File]::Copy("$root/assets/branding/default/$icon","$game/assets/icon-$i.png")
        }
        else{[IO.File]::WriteAllText("$game/assets/data-$i.txt","data")}
    }
    $gui=Get-BeGuiRoot -Editor "$root/editor"
    $w=Get-Wang
    Push-Location "$root/editor"
    try {
        $bin=Invoke-BeBuildBin -Wang $w -Root "$root/editor" -Entry tests/ImportFrames.wang -OutDir "$($run.FullName)/bin" -LockedEditor -RequireOwnership -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300 -SlotWaitSeconds 30
        $font=[IO.Directory]::CreateDirectory("$($bin.Exe.DirectoryName)/fonts")
        foreach($file in 'NotoSansSC-Regular.ttf','NotoSerifSC-Regular.ttf'){[IO.File]::Copy("$gui/fonts/private/$file","$($font.FullName)/$file")}
    }finally{Pop-Location}
    Invoke-BeProcess $bin.Exe.FullName @($game,"$game/view.bmp","$Files","$Images") 240 -EditorShell -SlotWaitSeconds 30
    $out=[IO.Directory]::CreateDirectory("$root/build/shots").FullName
    if(!(Convert-BeBmpToPng "$game/view.bmp" "$out/asset-import.png")){throw 'Missing import frame'}
    if(Test-Path "$game/Editor/asset-index.json"){throw 'Browser wrote to project'}
} finally { Close-BeRunCache $run }
