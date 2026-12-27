#requires -Version 7.7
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
try {
    $project="$($run.FullName)/demo3d"
    $env:LOCALAPPDATA=[IO.Directory]::CreateDirectory("$($run.FullName)/profile").FullName
    @('[Workspace]','Language=zh-CN','Typeface=BlackEngine Sans') | Set-Content -LiteralPath "$env:LOCALAPPDATA/BlackEngine-Editor.ini"
    & "$engine/tools/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $project | Out-Null
    $hash=(Get-FileHash -LiteralPath "$project/assets/main.scene").Hash
    Push-Location -LiteralPath $editor
    try {
        Invoke-BeProcess $wang @('check','tests/RecordingProbe.wang','--ownership') 180 -SlotWaitSeconds 30
        $build=Invoke-BeBuildBin -Wang $wang -Entry 'tests/RecordingProbe.wang' -Root $editor -LockedEditor -RequireOwnership -OutDir "$($run.FullName)/bin" -TimeoutSeconds 420 -SlotWaitSeconds 30 -ExtraArgs @('--backend','native','--no-plugins')
    } finally {Pop-Location}
    $fonts=[IO.Directory]::CreateDirectory("$($build.Exe.DirectoryName)/fonts")
    Copy-Item -LiteralPath "$gui/fonts/private/NotoSansSC-Regular.ttf" -Destination $fonts.FullName
    Push-Location -LiteralPath $project
    try {Invoke-BeProcess $build.Exe.FullName @($project,$engine) 100 -SlotWaitSeconds 30}
    finally {Pop-Location}
    if((Get-FileHash -LiteralPath "$project/assets/main.scene").Hash -cne $hash){throw 'Unexpected scene write'}
    $evidence=[IO.Directory]::CreateDirectory("$engine/build/shots/recording-$([guid]::NewGuid().ToString('N'))").FullName
    foreach($name in 'menu','editor'){
        $bmp="$project/$name.bmp"
        $frame=Read-BeBmpInfo $bmp
        if($frame.Width -lt 1110 -or $frame.Height -lt 683 -or (Get-BeBmpSampleColors $frame 13) -lt 16){throw "Incomplete capture $name"}
        if(!(Convert-BeBmpToPng $bmp "$evidence/$name.png")){throw "PNG conversion failed for $name"}
    }
    $folder="$env:LOCALAPPDATA/BlackEngine/Editor/Recordings"
    foreach($target in 'Editor','Scene','Game'){
        $files=@(Get-ChildItem -LiteralPath $folder -File -Filter "$target-*.mp4")
        if($files.Count -ne 1 -or $files[0].Length -lt 1024){throw "Incomplete recording for $target"}
        $file=$files[0].FullName
        if($IsMacOS){
            $report=(& /usr/bin/avmediainfo $file 2>&1) -join [Environment]::NewLine
            if($LASTEXITCODE -ne 0 -or $report -notmatch 'H\.264' -or $report -notmatch 'Track count: 1\b' -or
               $report -notmatch 'System support for decoding this track: Yes' -or $report -notmatch 'Movie analyzed with 0 error' -or
               $report -notmatch 'Duration: ([\d.]+) seconds' -or [double]$Matches[1] -lt 0.35){throw $report}
            $report | Select-String -Pattern 'Duration:|Dimensions:|Format:|Nominal frame rate:' -AllMatches | ForEach-Object {
                $_.Line.Split([char]10) | Where-Object {$_ -match '^(Duration:|\s+Dimensions:|\s+Format:|\s+Nominal frame rate:)'}
            }
        }
        Copy-Item -LiteralPath $file -Destination "$evidence/$target.mp4"
    }
    $evidence
} finally {
    $env:LOCALAPPDATA=$previous
    Close-BeRunCache $run
}
