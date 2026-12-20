#requires -Version 7.7
param([string]$Wang=$env:WANG_EXE,[string]$Engine="$PSScriptRoot/../..")
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../../tools/resolve-gui.ps1"
$guiRoot=Get-BeGuiRoot
Set-StrictMode -Version Latest
$root=[IO.Path]::GetFullPath("$PSScriptRoot/..")
. "$PSScriptRoot/../tools/resolve-compiler.ps1"
$Wang=Resolve-EditorCompiler $Wang
$Engine=(Get-Item -LiteralPath $Engine).FullName
$out=[IO.Directory]::CreateDirectory("$root/build/scene-visibility-$([guid]::NewGuid().ToString('N'))").FullName
$project="$out/场景 QA"
"Scene visibility evidence: $out"
$previous=$env:LOCALAPPDATA
$env:LOCALAPPDATA=[IO.Directory]::CreateDirectory("$out/local").FullName
function Sample([Drawing.Bitmap]$Bmp,[int]$X,[int]$Y) {
    $red=0; $green=0; $blue=0
    $data=[byte[]]::new(17*17*3)
    $i=0
    for ($a=$X-8;$a -le $X+8;++$a) {
        for ($b=$Y-8;$b -le $Y+8;++$b) {
            $c=$Bmp.GetPixel($a,$b)
            if ($c.R -gt $c.B+24 -and $c.R -gt $c.G+24) { $red++ }
            if ($c.G -gt $c.R+24 -and $c.G -gt $c.B+24) { $green++ }
            if ($c.B -gt $c.R+24 -and $c.B -gt $c.G+24) { $blue++ }
            $data[$i++]=$c.R; $data[$i++]=$c.G; $data[$i++]=$c.B
        }
    }
    return [ordered]@{red=$red;green=$green;blue=$blue;sha256=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($data))}
}
Push-Location -LiteralPath $root
try {
    Invoke-BeBuildBin -Wang $Wang -Entry 'tests/SceneVisibility.wang' -OutDir "$out/bin" -Root (Split-Path $PSScriptRoot) -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300
    Copy-Item -Recurse -LiteralPath "$guiRoot/fonts/private" -Destination "$out/bin/fonts"
    & "$Engine/tools/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $project
    if ($LASTEXITCODE) { throw 'Disposable project creation failed' }
    [IO.File]::WriteAllText("$project/.editor-disposable",'yes')
    # Centers project to the same screen point at the Editor's initial
    # yaw and pitch. The camera-facing red cube completely covers blue.
    $scene="$project/assets/main.scene"
    if ((Get-Item -LiteralPath "$project/assets").LinkType -or (Get-Item -LiteralPath $scene).LinkType) {
        throw 'Expected a plain disposable scene'
    }
    $fixture=@'
{
  "format":"be.scene/1",
  "camera":{"eye":[3.6,3.6,6.2],"target":[0,0.55,0],"fov":41},
  "sun":{"direction":[-0.35,-1,-0.65],"intensity":0.85,"ambient":0.32},
  "nodes":[
    {"id":1,"name":"Front","mesh":"cube","rgb":"FF2107","position":[0.9,0.92,1.535],"scale":[1.32,1.32,1.32]},
    {"id":0,"name":"Back","mesh":"cube","rgb":"0528FF","position":[0,0,0],"scale":[1.08,1.08,1.08]},
    {"id":9223372036854775807,"name":"Hill","mesh":"cube","rgb":"09F320","position":[-2.3,0,0],"scale":[1,1,1]}
  ]
}
'@
    [IO.File]::WriteAllText($scene,$fixture)
    $files=@($scene,"$project/assets/game.graph.json","$project/game.settings.json","$project/player.settings.json","$project/src/gameplay.wang")
    $before=(Get-FileHash -LiteralPath $files).Hash -join ':'
    function Probe([string]$Mode) {
        & "$out/bin/BlackEngine-Editor.exe" $project $Engine $out $Mode | Tee-Object -FilePath "$out/$Mode.log"
        if ($LASTEXITCODE -or !(Select-String -LiteralPath "$out/$Mode.log" -SimpleMatch 'Scene visibility HWND PASS')) {
            throw "Native visibility test failed: $out/$Mode.log"
        }
    }
    Probe main
    $private=$env:LOCALAPPDATA
    $saved=@(Get-ChildItem -LiteralPath "$private/BlackEngine/Editor/visibility" -Filter '*.bev' -File)
    if ($saved.Count -ne 1 -or $saved[0].LinkType) { throw 'Expected one private visibility record' }
    $path=$saved[0].FullName
    $body=[IO.File]::ReadAllText($path)
    [IO.File]::Copy($path,"$out/saved.bev")
    $env:LOCALAPPDATA=[IO.Directory]::CreateDirectory("$out/other").FullName
    Probe other
    $env:LOCALAPPDATA=$private
    # A stale ID is ignored; a duplicated ID invalidates the entire mask.
    [IO.File]::WriteAllText($path,$body+[char]10+'7:3')
    Probe restore
    [IO.File]::WriteAllText($path,$body+[char]10+'0:1')
    Probe corrupt
    if (((Get-FileHash -LiteralPath $files).Hash -join ':') -cne $before -or [IO.Path]::Exists("$project/build")) {
        throw 'Scene UI test changed the project or launched a build'
    }
    # Only this explicit authoring pass saves the disposable scene. Restore
    # with the real Undo + Save path, then verify both file sets separately.
    [IO.File]::WriteAllText($path,$body)
    Probe prune
    if ([IO.File]::ReadAllText($path) -cne "BEV1`n0:2`n9223372036854775807:1" -or
        ((Get-FileHash -LiteralPath $files).Hash -join ':') -cne $before) {
        throw 'Saving a deletion failed to clear exactly its flags or Undo failed to restore the scene'
    }
    $roi=Select-String -LiteralPath "$out/main.log" -Pattern '^ROI (\d+) (\d+) (\d+) (\d+)$'
    if (!$roi) { throw 'Missing projected positions' }
    $centers=$roi.Matches[0].Groups
    Add-Type -AssemblyName System.Drawing
    $pixels=[ordered]@{}
    foreach ($name in 'front','hidden','restored','isolated','none','game','unpickable','through','restore') {
        $bmp=[Drawing.Bitmap]::new("$out/$name.bmp")
        try {
            $bmp.Save("$out/$name.png",[Drawing.Imaging.ImageFormat]::Png)
            $pixels[$name]=[ordered]@{
                center=Sample $bmp $centers[1].Value $centers[2].Value
                side=Sample $bmp $centers[3].Value $centers[4].Value
            }
        } finally { $bmp.Dispose() }
    }
    $pixels | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath "$out/pixels.json"
    foreach ($name in 'front','restored','unpickable','through','game') {
        if ($pixels[$name].center.red -lt 250) { throw "Front geometry vanished at $name" }
    }
    if ($pixels.hidden.center.blue -lt 250 -or $pixels.isolated.center.blue -lt 250 -or
        $pixels.restore.center.blue -lt 250 -or $pixels.restore.side.green -gt 10 -or $pixels.game.side.green -lt 250 -or
        $pixels.hidden.side.green -lt 250 -or $pixels.isolated.side.green -gt 10 -or
        # One red and one blue grid axis cross the origin (17 samples each).
        $pixels.none.center.red -gt 34 -or $pixels.none.center.blue -gt 34 -or
        $pixels.hidden.center.sha256 -cne $pixels.restore.center.sha256 -or
        $pixels.game.center.sha256 -cne $pixels.through.center.sha256 -or
        $pixels.front.center.sha256 -cne $pixels.restored.center.sha256 -or
        $pixels.front.center.sha256 -cne $pixels.unpickable.center.sha256 -or
        $pixels.isolated.side.sha256 -cne $pixels.none.side.sha256) {
        throw "Unexpected draw or pick-only mask: $out/pixels.json"
    }
    "Scene visibility WGL PASS: nine captures; overlapping cubes, temporary isolation, Game, both columns, selection, input, undo and per-user restarts. $out"
} finally { $env:LOCALAPPDATA=$previous; Pop-Location }
