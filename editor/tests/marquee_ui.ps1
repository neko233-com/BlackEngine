#requires -Version 7.7
param([string]$Wang=$env:WANG_EXE,[string]$Engine="$PSScriptRoot/../..",[switch]$AllowForeground)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../../tools/resolve-gui.ps1"
$guiRoot=Get-BeGuiRoot
& "$PSScriptRoot/require-foreground.ps1" -AllowForeground:$AllowForeground
Set-StrictMode -Version Latest
$root=[IO.Path]::GetFullPath("$PSScriptRoot/..")
. "$PSScriptRoot/../tools/resolve-compiler.ps1"
$Wang=Resolve-EditorCompiler $Wang
$Engine=(Get-Item -LiteralPath $Engine).FullName
$out=[IO.Directory]::CreateDirectory("$root/build/marquee-$([guid]::NewGuid().ToString('N'))").FullName
$project="$out/框选 QA"
"Marquee evidence: $out"
$previous=$env:LOCALAPPDATA
$env:LOCALAPPDATA=[IO.Directory]::CreateDirectory("$out/local").FullName
function Sample([string]$name,[int]$left,[int]$top,[int]$right,[int]$bottom,[int]$cx,[int]$cy) {
    $bmp=[Drawing.Bitmap]::new("$out/$name.bmp")
    try {
        $bmp.Save("$out/$name.png",[Drawing.Imaging.ImageFormat]::Png)
        # Require all four edges, not merely the presence of the accent
        # color somewhere in the UI. Tolerate raster rounding by two pixels.
        $counts=[ordered]@{left=0;right=0;top=0;bottom=0;green=0}
        for ($pad=-2;$pad -le 2;++$pad) {
            for ($x=$left+4;$x -le $right-4;++$x) {
                if (($bmp.GetPixel($x,$top+$pad).ToArgb() -band 0xffffff) -eq 0x69b7ff) { $counts.top++ }
                if (($bmp.GetPixel($x,$bottom+$pad).ToArgb() -band 0xffffff) -eq 0x69b7ff) { $counts.bottom++ }
            }
            for ($y=$top+4;$y -le $bottom-4;++$y) {
                if (($bmp.GetPixel($left+$pad,$y).ToArgb() -band 0xffffff) -eq 0x69b7ff) { $counts.left++ }
                if (($bmp.GetPixel($right+$pad,$y).ToArgb() -band 0xffffff) -eq 0x69b7ff) { $counts.right++ }
            }
        }
        for ($x=$cx-6;$x -le $cx+6;++$x) {
            for ($y=$cy-6;$y -le $cy+6;++$y) {
                $c=$bmp.GetPixel($x,$y)
                if ($c.G -gt $c.R+24 -and $c.G -gt $c.B+24) { $counts.green++ }
            }
        }
        return $counts
    } finally { $bmp.Dispose() }
}
Push-Location -LiteralPath $root
try {
    Invoke-BeBuildBin -Wang $Wang -Entry 'tests/MarqueeUi.wang' -OutDir "$out/bin" -Root (Split-Path $PSScriptRoot) -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300
    Copy-Item -Recurse -LiteralPath "$guiRoot/fonts/private" -Destination "$out/bin/fonts"
    & "$Engine/tools/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $project
    if ($LASTEXITCODE) { throw 'Disposable project creation failed' }
    [IO.File]::WriteAllText("$project/.editor-disposable",'yes')
    $scene="$project/assets/main.scene"
    if ((Get-Item -LiteralPath "$project/assets").LinkType -or (Get-Item -LiteralPath $scene).LinkType) {
        throw 'Expected a plain disposable scene'
    }
    # Stable unsorted IDs. The green cube covers the smaller yellow one
    # along the center ray for both the orthographic and perspective lenses.
    $fixture=@'
{
  "format":"be.scene/1",
  "camera":{"eye":[3.6,3.6,6.2],"target":[0,0.55,0],"fov":41},
  "sun":{"direction":[-0.35,-1,-0.65],"intensity":0.85,"ambient":0.32},
  "nodes":[
    {"id":7,"name":"Left","mesh":"cube","rgb":"FF240D","position":[-1.73,0,1.01],"scale":[0.75,0.75,0.75]},
    {"id":0,"name":"Front","mesh":"cube","rgb":"0AE524","position":[0,0,0],"scale":[0.96,0.96,0.96]},
    {"id":17,"name":"Behind","mesh":"cube","rgb":"FFD420","position":[-0.45,-0.46,-0.768],"scale":[0.24,0.24,0.24]},
    {"id":4,"name":"Right","mesh":"cube","rgb":"1849FF","position":[1.73,0,-1.01],"scale":[0.75,0.75,0.75]}
  ]
}
'@
    [IO.File]::WriteAllText($scene,$fixture)
    $files=@($scene,"$project/assets/game.graph.json","$project/game.settings.json","$project/player.settings.json","$project/src/gameplay.wang")
    $before=(Get-FileHash -LiteralPath $files).Hash -join ':'
    & "$out/bin/BlackEngine-Editor.exe" $project $Engine $out | Tee-Object -FilePath "$out/main.log"
    if ($LASTEXITCODE -or !(Select-String -LiteralPath "$out/main.log" -SimpleMatch 'Marquee HWND PASS')) {
        throw "Native marquee test failed: $out/main.log"
    }
    if (((Get-FileHash -LiteralPath $files).Hash -join ':') -cne $before) { throw 'Unexpected project write' }
    Add-Type -AssemblyName System.Drawing
    $pixels=[ordered]@{}
    foreach ($mode in 'ortho','perspective') {
        $roi=Select-String -LiteralPath "$out/main.log" -Pattern "^ROI $mode (\d+) (\d+) (\d+) (\d+) (\d+) (\d+)$"
        if (!$roi) { throw "No rectangle for $mode" }
        $r=$roi.Matches[0].Groups
        foreach ($action in 'clear','drag','selected','through','clamped') {
            $name="$mode-$action"
            $pixels[$name]=Sample $name $r[1].Value $r[2].Value $r[3].Value $r[4].Value $r[5].Value $r[6].Value
        }
    }
    $pixels | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath "$out/pixels.json"
    foreach ($name in $pixels.Keys) {
        $p=$pixels[$name]
        foreach ($edge in 'left','right','top','bottom') {
            if (($name.EndsWith('-drag') -and $p[$edge] -lt 100) -or
                (!$name.EndsWith('-drag') -and $p[$edge] -gt 10)) {
                throw "Unexpected $edge border on $name : $out/pixels.json"
            }
        }
        if (($name.EndsWith('-clear') -or $name.EndsWith('-through')) -and $p.green -lt 150) {
            throw "Front geometry missing despite pick-only mask: $out/pixels.json"
        }
    }
    "Marquee WGL PASS: two projections, occlusion and masks, modifier sets, cancellation, capture and no edits. $out"
} finally { $env:LOCALAPPDATA=$previous; Pop-Location }
