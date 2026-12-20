#requires -Version 7.7
param([string]$Wang=$env:WANG_EXE,[string]$Engine="$PSScriptRoot/../..",[switch]$Players,[switch]$AllowForeground)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../../tools/resolve-gui.ps1"
$guiRoot=Get-BeGuiRoot
& "$PSScriptRoot/require-foreground.ps1" -AllowForeground:$AllowForeground
Set-StrictMode -Version Latest
$root=[IO.Path]::GetFullPath("$PSScriptRoot/..")
. "$PSScriptRoot/../tools/resolve-compiler.ps1"
$Wang=Resolve-EditorCompiler $Wang
$Engine=(Get-Item -LiteralPath $Engine).FullName
$out=[IO.Directory]::CreateDirectory("$root/build/snapping-ui-$([guid]::NewGuid().ToString('N'))").FullName
$project="$out/吸附 QA"
"Scene snapping evidence: $out"
$previous=$env:LOCALAPPDATA
$previousWang=$env:WANG_EXE
$env:WANG_EXE=$Wang
$env:LOCALAPPDATA=[IO.Directory]::CreateDirectory("$out/local").FullName
Push-Location -LiteralPath $root
try {
    Invoke-BeBuildBin -Wang $Wang -Entry 'tests/SnappingUi.wang' -OutDir "$out/bin" -Root (Split-Path $PSScriptRoot) -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300
    Copy-Item -Recurse -LiteralPath "$guiRoot/fonts/private" -Destination "$out/bin/fonts"
    & "$Engine/tools/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $project
    if ($LASTEXITCODE) { throw 'Disposable project creation failed' }
    $scene="$project/assets/main.scene"
    foreach ($file in $project,"$project/assets",$scene) {
        if ((Get-Item -LiteralPath $file).LinkType) { throw "Expected regular path: $file" }
    }
    [IO.File]::WriteAllText("$project/.editor-disposable",'yes')
    # Unsorted IDs. The actor is displayed 0.65 above its authored position.
    $fixture=@"
{
  "format":"be.scene/1",
  "camera":{"eye":[3.6,3.6,6.2],"target":[0,0.55,0],"fov":41},
  "sun":{"direction":[-0.35,-1,-0.65],"intensity":0.85,"ambient":0.32},
  "nodes":[
    {"id":7,"name":"Follower","mesh":"cube","rgb":"FF2107","position":[-2.29,0.63,0.08],"scale":[0.8,0.6,0.4],"yaw":0.12},
    {"id":2,"name":"Witness","mesh":"pyramid","rgb":"0AD421","position":[2.12,0.47,0.39],"scale":[0.9,0.9,0.9]},
    {"id":9,"name":"Active","mesh":"cube","rgb":"1849FF","position":[0.18,0.19,-0.34],"scale":[0.4,0.8,0.6],"yaw":-0.27,"actor":1}
  ]
}
"@
    [IO.File]::WriteAllText($scene,$fixture)
    $files=@("$project/assets/game.graph.json","$project/game.settings.json","$project/player.settings.json","$project/src/gameplay.wang")
    $before=(Get-FileHash -LiteralPath $files).Hash -join ':'
    foreach ($step in 'edit','reopen') {
        & "$out/bin/BlackEngine-Editor.exe" $project $Engine $out $step | Tee-Object -FilePath "$out/$step.log"
        if ($LASTEXITCODE -or !(Select-String -LiteralPath "$out/$step.log" -SimpleMatch "Snapping HWND PASS $step")) {
            throw "Native snapping test failed: $out/$step.log"
        }
        if (((Get-FileHash -LiteralPath $files).Hash -join ':') -cne $before) { throw 'Unexpected project write' }
        $expected=$fixture | ConvertFrom-Json
        $expected.nodes[0].position=@(-2.5,0.5,0)
        $expected.nodes[2].position=@(0,0,-0.5)
        $saved=Get-Content -LiteralPath $scene -Raw | ConvertFrom-Json
        if (($saved | ConvertTo-Json -Depth 8) -cne ($expected | ConvertTo-Json -Depth 8)) {
            throw "Expected only two aligned source positions in $scene"
        }
        if ($step -eq 'edit') { $hash=(Get-FileHash -LiteralPath $scene).Hash }
        elseif ((Get-FileHash -LiteralPath $scene).Hash -cne $hash) { throw 'Reopen changed the scene' }
    }
    Add-Type -AssemblyName System.Drawing
    $roi=Select-String -LiteralPath "$out/edit.log" -Pattern '^Follower (\d+) (\d+)$'
    $x=[int]$roi.Matches[0].Groups[1].Value
    $y=[int]$roi.Matches[0].Groups[2].Value
    $samples=@{}
    foreach ($name in 'menu','filtered','automatic','cancel','increment','commit','perspective','push') {
        $bmp=[Drawing.Bitmap]::new("$out/$name.bmp")
        try {
            $bmp.Save("$out/$name.png",[Drawing.Imaging.ImageFormat]::Png)
            if ($name -in 'cancel','increment','commit') {
                # Sample the follower only. The active gizmo changes color at release.
                $pixels=[byte[]]::new(41*41*3)
                $i=0
                for ($a=$x-20;$a -le $x+20;++$a) {
                    for ($b=$y-20;$b -le $y+20;++$b) {
                        $c=$bmp.GetPixel($a,$b)
                        $pixels[$i++]=$c.R; $pixels[$i++]=$c.G; $pixels[$i++]=$c.B
                    }
                }
                $samples[$name]=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($pixels))
            }
        } finally { $bmp.Dispose() }
    }
    $samples | ConvertTo-Json | Set-Content -LiteralPath "$out/pixels.json"
    if ($samples.increment -cne $samples.commit -or $samples.cancel -ceq $samples.commit) {
        throw "Expected the moved follower to match preview, not the cancelled pose: $out/pixels.json"
    }
    "Scene snapping WGL PASS: modifiers, group transforms, cancellation, history, shortcuts, search, alignment and fresh-process reopen. $out"
    if ($Players) {
        $env:LOCALAPPDATA=$previous
        $report=& "$PSScriptRoot/authored-players.ps1" -Engine $Engine -Project $project -Evidence $out
        # Matching four hashes alone wouldn't catch a shared cooker baking
        # display offsets. Read each packed anchor and binding independently.
        $bytes=[IO.File]::ReadAllBytes("$out/players/web/base.bemesh")
        if ($bytes.Length -ne (21+30*33)*4) { throw 'Expected 30 triangles without a behavior table' }
        $byColor=@{}
        foreach ($node in $expected.nodes) {
            $byColor[[Convert]::ToInt32($node.rgb,16)]=$node
        }
        $counts=@{}
        for ($i=21*4; $i -lt $bytes.Length; $i+=11*4) {
            $color=[int][BitConverter]::ToSingle($bytes,$i+24)
            $node=$byColor[$color]
            if (!$node) { throw "Unexpected packed color: $color" }
            for ($axis=0;$axis -lt 3;++$axis) {
                $value=[BitConverter]::ToSingle($bytes,$i+28+4*$axis)
                if ($value -ne [float]$node.position[$axis]) { throw "Wrong packed anchor on node $($node.id), axis $axis" }
            }
            $binding=if ($node.id -eq 9) { 1280 } else { 0 }
            if ([BitConverter]::ToSingle($bytes,$i+40) -ne $binding) { throw "Incorrect binding on node $($node.id)" }
            $counts[$node.name]+=1
        }
        if ($counts.Follower -ne 36 -or $counts.Active -ne 36 -or $counts.Witness -ne 18) { throw 'Missing vertices' }
        $report.anchors=$counts
        $report | ConvertTo-Json | Set-Content -LiteralPath "$out/players.json"
        "PASS: saved main.scene -> 4 packages and 90 authored anchors; $out/players.json"
        # A non-default asset group must not displace the authored main scene.
        $nightDir=[IO.Directory]::CreateDirectory("$out/night").FullName
        $alternate=& "$PSScriptRoot/authored-players.ps1" -Engine $Engine -Project $project -Evidence $nightDir -Night
        if ($alternate.sha256 -cne $report.sha256 -or (Get-FileHash -LiteralPath $scene).Hash -cne $hash) {
            throw 'Selecting night changed main.scene or its cooked geometry'
        }
        $alternate | ConvertTo-Json | Set-Content -LiteralPath "$nightDir/players.json"
        "PASS: 4 night exports carry both the selected scene and original main.scene; $nightDir/players.json"
    }
} finally { $env:LOCALAPPDATA=$previous; $env:WANG_EXE=$previousWang; Pop-Location }
