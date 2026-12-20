#requires -Version 7.7
# Two hidden native sessions, one fresh project. -Players exports, never installs.
param([string]$Wang=$env:WANG_EXE,[string]$Engine="$PSScriptRoot/../..",[switch]$Players)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../../tools/resolve-gui.ps1"
$guiRoot=Get-BeGuiRoot
Set-StrictMode -Version Latest
$root=(Get-Item -LiteralPath "$PSScriptRoot/..").FullName
$Engine=(Get-Item -LiteralPath $Engine).FullName
. "$PSScriptRoot/../tools/resolve-compiler.ps1"
$Wang=Resolve-EditorCompiler $Wang
$out=[IO.Directory]::CreateDirectory("$root/build/material-ui-$([guid]::NewGuid().ToString('N'))").FullName
"Material evidence: $out"
$app="$out/材质 QA"
$scene=[IO.Path]::GetFullPath("$app/assets/main.scene")
$profileDir=[IO.Directory]::CreateDirectory("$out/profile").FullName

function ProtectedFiles {
    (Get-ChildItem -File -Force -Recurse -LiteralPath $app | Sort-Object FullName | ForEach-Object {
        if ($_.LinkType) { throw 'Unexpected link in fixture' }
        if ($_.FullName -ne $scene) { $_.FullName+':'+(Get-FileHash -LiteralPath $_.FullName).Hash }
    }) -join [Environment]::NewLine
}
function Probe($mode) {
    $si=[Diagnostics.ProcessStartInfo]::new("$out/bin/BlackEngine-Editor.exe")
    $si.WorkingDirectory=$out
    $si.Environment['LOCALAPPDATA']=$profileDir
    $si.UseShellExecute=$false
    $si.CreateNoWindow=$true
    $si.WindowStyle='Hidden'
    $si.RedirectStandardOutput=$true
    $si.RedirectStandardError=$true
    foreach ($arg in $app,$Engine,$out,$mode) { $si.ArgumentList.Add($arg) }
    $child=[Diagnostics.Process]::Start($si)
    try {
        $stdout=$child.StandardOutput.ReadToEndAsync()
        $stderr=$child.StandardError.ReadToEndAsync()
        if (!$child.WaitForExit(120000)) { $child.Kill();throw "Timed out: $mode" }
        $log=$stdout.GetAwaiter().GetResult()+$stderr.GetAwaiter().GetResult()
        $log | Tee-Object -FilePath "$out/$mode.log" | Out-Host
        if ($child.ExitCode -or !$log.Contains("Material HWND PASS $mode")) {
            throw "Material probe failed: $out/$mode.log"
        }
    } finally { $child.Dispose() }
}
# Independent equivalent of player.wgsl's repeat + linear RGBA coverage.
# Return multipliers, not pre-multiplied colors or a rescaled thumbnail.
function Detail([byte[]]$rgba,[double]$u,[double]$v) {
    $u=$u*8-0.5; $v=$v*8-0.5
    $i=[Math]::Floor($u); $j=[Math]::Floor($v)
    $u-=$i; $v-=$j
    $texel=[double[]]::new(4)
    for ($dy=0;$dy -lt 2;$dy++) {
        for ($dx=0;$dx -lt 2;$dx++) {
            $p=4*((([int]$j+$dy) -band 7)*8+(([int]$i+$dx) -band 7))
            $w=(1-[Math]::Abs($dx-$u))*(1-[Math]::Abs($dy-$v))/255
            for ($k=0;$k -lt 4;$k++) { $texel[$k]+=$w*$rgba[$p+$k] }
        }
    }
    foreach ($k in 0..2) { 1+($texel[$k]-1)*$texel[3] }
}
function DeckPixels($images,$layers,$equivalent,$view) {
    $rows=@(Select-String -LiteralPath "$out/edit.log" -Pattern "^Camera $view (\d+) (\d+) ([0-9.]+)$")
    if ($rows.Count -ne 1) { throw "Missing camera: $view" }
    $cx,$cy,$zoom=$rows[0].Matches[0].Groups[1..3] | ForEach-Object { [double]$_.Value }
    $angle=if ($view -eq 'Scene') { 0.54 } else { 0.53 }
    $c=[Math]::Cos($angle); $s=[Math]::Sin($angle)
    $result=[ordered]@{top=0;side=0;maxError=0;maskDelta=0;outline=0;modeDelta=0}
    $flat=@{}
    # Sample two repeated tiles between the raised seams, then the +X
    # face. Project interior targets and invert at actual pixel centers.
    foreach ($face in 'top','side') {
        $n=if ($face -eq 'top') { 12 } else { 4 }
        for ($i=0;$i -lt 24;$i++) {
            for ($j=0;$j -lt $n;$j++) {
                $x=1.12+($i%12)*0.069+[Math]::Floor($i/12)
                $z=1.12+$j*0.069; $y=0
                if ($face -eq 'side') { $z=$x; $x=3.7; $y=-0.11-$j*0.08 }
                $px=[int][Math]::Floor($cx+$zoom*($c*$x-$s*$z))
                $py=[int][Math]::Floor($cy+$zoom*(0.46*($s*$x+$c*$z)-0.89*$y))
                $a=($px+0.5-$cx)/$zoom; $b=($py+0.5-$cy)/$zoom
                if ($face -eq 'top') {
                    $u=$c*$a+$s*$b/0.46; $v=$c*$b/0.46-$s*$a
                    $light=1.0 # saturated diffuse + ambient on the top
                } else {
                    $u=(3.7*$c-$a)/$s
                    $v=(0.46*(3.7*$s+$c*$u)-$b)/0.89+0.23
                    $light=0.53 # ambient only on +X; local UV is zy
                }
                $result[$face]++
                $here="$view $face at $px,$py"
                $factors=@{off=@(1,1,1);stone=Detail $layers.stone $u $v;player=Detail $layers.player $u $v}
                $factors.tinted=$factors.player
                foreach ($name in 'off','stone','player','tinted') {
                    $base=if ($name -eq 'tinted') { 255,98,71 } else { 30,61,96 }
                    $pixel=$images[$name].GetPixel($px,$py)
                    $rgb=$pixel.R,$pixel.G,$pixel.B
                    for ($k=0;$k -lt 3;$k++) {
                        $want=[Math]::Round($base[$k]*$light*$factors[$name][$k])
                        $delta=[Math]::Abs($want-$rgb[$k])
                        if ($delta -gt 3) { throw "$here $name channel $k expected $want got $($rgb[$k])" }
                        $result.maxError=[Math]::Max($delta,[double]$result.maxError)
                    }
                }
                foreach ($name in $equivalent.Keys) {
                    if ($images[$name].GetPixel($px,$py).ToArgb() -ne $images[$equivalent[$name]].GetPixel($px,$py).ToArgb()) {
                        throw "$here $name differs from $($equivalent[$name])"
                    }
                }
                if ($images.unshaded.GetPixel($px,$py).ToArgb() -ne $images.stone.GetPixel($px,$py).ToArgb()) { $result.modeDelta++ }
                $invalid=$images.invalid.GetPixel($px,$py).ToArgb()
                if ($flat.Contains($face) -and $flat[$face] -ne $invalid) { throw "$here stale texture after invalidation" }
                $flat[$face]=$invalid
                if ($images.hidden.GetPixel($px,$py).ToArgb() -ne $images.stone.GetPixel($px,$py).ToArgb()) {
                    $result.maskDelta++
                }
            }
        }
    }
    # Only the selected Scene deck gets an orange silhouette at its lower edge.
    for ($x=$cx-10;$x -le $cx+10;$x++) {
        for ($y=[int]($cy+2.2*$zoom);$y -le $cy+2.55*$zoom;$y++) {
            if (($images.picked.GetPixel($x,$y).ToArgb() -band 0xFFFFFF) -eq 0xFFB13C) { $result.outline++ }
        }
    }
    if ($view -eq 'Scene') {
        if ($result.modeDelta -lt 250) { throw "Scene material switch has no effect" }
        if ($result.maskDelta -lt 250 -or $result.outline -lt 20) { throw 'Missing Scene hide or pick outline' }
    } elseif ($result.modeDelta -or $result.maskDelta -or $result.outline) { throw 'Scene visibility or pick outline leaked into Game' }
    return $result
}
function Frames {
    Add-Type -AssemblyName System.Drawing
    $equivalent=@{initial='stone';tiles='stone';restored='stone';picked='stone';'undo-player'='stone'
        replacement='player';'undo-tint'='player';saved='tinted';reopen='tinted'}
    $surfaces=@('off','stone','player','tinted','invalid','hidden','unshaded')+@($equivalent.Keys)
    foreach ($label in ($surfaces+@('layers','mixed','filtered','layers-zh'))) {
        $bmp=[Drawing.Bitmap]::new("$out/$label.bmp")
        try {
            if ($bmp.Width -ne 1920 -or $bmp.Height -ne 1080) { throw "Not Full HD: $label" }
            $bmp.Save("$out/$label.png",[Drawing.Imaging.ImageFormat]::Png)
        } finally { $bmp.Dispose() }
    }
    $images=@{}; $layers=@{}; $changes=[ordered]@{}
    try {
        foreach ($name in 'stone','player') {
            $asset=Get-Content -Raw -LiteralPath "$app/assets/$name.texture.json" | ConvertFrom-Json -AsHashtable
            $hex=($asset.rows -join '').ToCharArray() | ForEach-Object { $asset.palette[[string]$_] }
            $layers[$name]=[Convert]::FromHexString(($hex -join ''))
        }
        foreach ($name in $surfaces) { $images[$name]=[Drawing.Bitmap]::new("$out/$name.png") }
        foreach ($view in 'Scene','Game') { $changes[$view]=DeckPixels $images $layers $equivalent $view }
    } finally { foreach ($image in $images.Values) { $image.Dispose() } }
    # Keep the original Inspector and thumbnail checks separate from deck pixels.
    $initial=[Drawing.Bitmap]::new("$out/initial.png")
    $savedFrame=[Drawing.Bitmap]::new("$out/saved.png")
    $reopened=[Drawing.Bitmap]::new("$out/reopen.png")
    try {
        foreach ($field in 'layer','tint','spin') {
            $rows=@(Select-String -LiteralPath "$out/edit.log" -Pattern "^Control $field (\d+) (\d+) (\d+) (\d+)$")
            if ($rows.Count -ne 1) { throw "Missing hitbox: $field" }
            $x,$y,$w,$h=$rows[0].Matches[0].Groups[1..4] | ForEach-Object { [int]$_.Value }
            $count=0
            for ($i=$x;$i -lt $x+$w;$i++) {
                for ($j=$y;$j -lt $y+$h;$j++) {
                    $pixel=$savedFrame.GetPixel($i,$j).ToArgb()
                    if ($reopened.GetPixel($i,$j).ToArgb() -ne $pixel) { throw "$field changed on reopen at $i,$j" }
                    if ($initial.GetPixel($i,$j).ToArgb() -ne $pixel) { $count++ }
                }
            }
            if (!$count) { throw "No visible $field change" }
            $changes[$field]=$count
        }
        $tileFrame=[Drawing.Bitmap]::new("$out/tiles.png")
        try {
            $stone=0
            $delta=0
            for ($y=590;$y -lt 820;$y++) {
                for ($x=1600;$x -lt 1900;$x++) {
                    $rgb=$tileFrame.GetPixel($x,$y).ToArgb() -band 0xFFFFFF
                    if ($rgb -eq 0xB04128) { $stone++ }
                    if ($rgb -ne ($initial.GetPixel($x,$y).ToArgb() -band 0xFFFFFF)) { $delta++ }
                }
            }
            if ($stone -lt 700 -or $delta -lt 1200) { throw "No independent texture tiling evidence: $stone, $delta" }
            $changes.stonePixels=$stone
            $changes.tileDelta=$delta
        } finally { $tileFrame.Dispose() }
        $changes | ConvertTo-Json | Set-Content -LiteralPath "$out/changed-pixels.json"
    } finally { $initial.Dispose();$savedFrame.Dispose();$reopened.Dispose() }
}
function ReadScene { Get-Content -Raw -LiteralPath $scene | ConvertFrom-Json -AsHashtable -DateKind String }
function Encode($value) { ConvertTo-Json -InputObject $value -Depth 16 -Compress }

Push-Location -LiteralPath $root
$oldWang=$env:WANG_EXE
try {
    $env:WANG_EXE=$Wang
    Invoke-BeBuildBin -Wang $Wang -Entry 'tests/MaterialUi.wang' -OutDir "$out/bin" -Root (Split-Path $PSScriptRoot) -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300
    Copy-Item -Recurse -LiteralPath "$guiRoot/fonts/private" -Destination "$out/bin/fonts"
    & "$Engine/tools/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $app
    if ($LASTEXITCODE) { throw 'Cannot create disposable gameplay project' }
    foreach ($path in $app,"$app/assets",$scene) {
        if ((Get-Item -LiteralPath $path).LinkType) { throw 'Expected plain project files' }
    }
    [IO.File]::WriteAllText("$app/.editor-disposable",'material-ui')
    $protected=ProtectedFiles
    $expected=ReadScene
    $deck=$expected.nodes[0]
    if ($deck.id -ne 0 -or $deck.mesh -cne 'cube' -or $deck.layer -ne 2 -or $deck.Contains('spin') -or $deck.Contains('tint')) {
        throw 'Unexpected Demo3D deck fixture'
    }
    $deck.layer=1;$deck.tint=$true;$deck.spin=$true
    Probe edit
    if ((ProtectedFiles) -cne $protected -or (Encode (ReadScene)) -cne (Encode $expected)) {
        throw 'Expected only layer, tint and spin on the deck to change'
    }
    $saved=(Get-FileHash -LiteralPath $scene).Hash
    Probe reopen
    if ((ProtectedFiles) -cne $protected -or (Get-FileHash -LiteralPath $scene).Hash -cne $saved) {
        throw 'Reopen modified the project'
    }
    Frames
    $doc=& "$Engine/tools/read-scene.ps1" -Scene $scene
    $node=$doc.nodes[0]
    if ($node.id -ne 0 -or $node.layer -ne 1 -or !$node.tint -or !$node.spin -or $node.rgb -cne '1E3D60') {
        throw 'Engine did not resolve the saved deck material'
    }
    $node | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath "$out/engine-deck.json"
    'PASS: 1920x1080 Scene and stopped Game deck, picking, external refresh, Inspector, save, reopen, engine readback and isolation'
    if ($Players) {
        $plan=& "$Engine/tools/project-graph.ps1" -Project $app
        $mesh=& "$PSScriptRoot/authored-players.ps1" -Engine $Engine -Project $app -Evidence $out
        $texture=& "$Engine/tools/verify-player-texture.ps1" -Texture $plan.Selected.texture -Project $app -Dist "$out/players" -Summary
        if ($mesh.copies -ne 4 -or $mesh.format -cne 'BE2' -or $texture.copies -ne 4 -or $texture.format -cne 'BTX2') {
            throw 'Incomplete material export verification'
        }
        # BE2: no behavior table here. The first 36 vertices are the deck.
        # Actor 0 with layer=1, spin and tint uses compact material code 1.
        $bytes=[IO.File]::ReadAllBytes("$out/players/web/base.bemesh")
        $color=[Convert]::ToInt32($plan.MainTint,16)
        for ($vertex=0;$vertex -lt 36;$vertex++) {
            $pos=84+44*$vertex
            if ([BitConverter]::ToSingle($bytes,$pos+24) -ne $color -or [BitConverter]::ToSingle($bytes,$pos+40) -ne 1) {
                throw "Wrong baked tint or material binding at deck vertex $vertex"
            }
        }
        if ((ProtectedFiles) -cne $protected -or (Get-FileHash -LiteralPath $scene).Hash -cne $saved) {
            throw 'Packaging modified the project'
        }
        [ordered]@{mesh=$mesh;texture=$texture;deckVertices=36;materialCode=1;tint=$plan.MainTint} |
            ConvertTo-Json -Depth 8 | Set-Content -LiteralPath "$out/players.json"
        'PASS: BE2 deck vertices and matching BE2/BTX2 in Windows, Android, Web and iOS source exports'
    }
} finally {
    Pop-Location
    $env:WANG_EXE=$oldWang
}
