#requires -Version 7.7
# Two hidden native sessions, one fresh project. No player process or installation.
param([string]$Wang=$env:WANG_EXE,[string]$Engine="$PSScriptRoot/../..")
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../../tools/resolve-gui.ps1"
$guiRoot=Get-BeGuiRoot
Set-StrictMode -Version Latest
$root=(Get-Item -LiteralPath "$PSScriptRoot/..").FullName
$Engine=(Get-Item -LiteralPath $Engine).FullName
. "$PSScriptRoot/../tools/resolve-compiler.ps1"
$Wang=Resolve-EditorCompiler $Wang
$out=[IO.Directory]::CreateDirectory("$root/build/shot-ui-$([guid]::NewGuid().ToString('N'))").FullName
"Camera evidence: $out"
$app="$out/镜头 QA"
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
        if ($child.ExitCode -or !$log.Contains("Camera HWND PASS $mode")) {
            throw "Camera probe failed: $out/$mode.log"
        }
    } finally { $child.Dispose() }
}
# Read the actual BE2 output of the player cooker. This fixture has no
# behavior, actors, textures or changing light: four differently colored
# opaque cubes, each 36 vertices. Use the baked positions, not editor math.
function Cook($path,$name) {
    $dest="$out/$name.bemesh"
    & "$Engine/tools/cook-scene.ps1" -Scene $path -OutFile $dest | Out-Host
    if ($LASTEXITCODE) { throw "Player scene cook failed: $name" }
    $bytes=[IO.File]::ReadAllBytes($dest)
    if ($bytes.Length -ne 84+4*36*44) { throw "Unexpected BE2 length: $name" }
    $data=[single[]]::new($bytes.Length/4)
    [Buffer]::BlockCopy($bytes,0,$data,0,$bytes.Length)
    if ($data[19] -ne 0 -or $data[20] -ne 1) { throw 'Expected constant white lighting' }
    return ,$data
}
function Client($row) {
    $x,$y,$width,$height=$row[0..3]
    $rw,$rh,$scale=$row[8..10]
    $w=$width; $h=$height
    if ($rw -and $rh) {
        if ($width*$rh -gt $height*$rw) { $w=[Math]::Floor($height*$rw/$rh+0.5) }
        else { $h=[Math]::Floor($width*$rh/$rw+0.5) }
    }
    $w=[int][Math]::Floor($w*$scale/100+0.5)
    $h=[int][Math]::Floor($h*$scale/100+0.5)
    $left=$x+[Math]::Floor(($width-$w)/2)
    $top=$y+[Math]::Floor(($height-$h)/2)
    return [Drawing.Rectangle]::new($left,$top,$w,$h)
}
function CheckProjection($label,$bmp,$area,[single[]]$data) {
    # web/player.wgsl and web/player.mjs: square column-major VP, x scaled
    # by h/w and both axes fit by min(1,w/h) in gameplay. No runtime pose.
    $fit=[Math]::Min(1.0,$area.Width/$area.Height)
    $radius=0.5*$area.Height*$fit
    $slots=$label -eq 'slots'
    $c=[Math]::Cos(0.53); $s=[Math]::Sin(0.53)
    $zoom=[Math]::Min($area.Width/8.5,$area.Height/5.1)
    $bounds=@{}
    for ($i=21;$i -lt $data.Length;$i+=11) {
        $x,$y,$z=$data[$i..($i+2)]
        $rgb=[int]$data[$i+6]
        if ($data[$i+10] -ne 0) { throw 'Expected untextured static geometry' }
        $w=$x*$data[3]+$y*$data[7]+$z*$data[11]+$data[15]
        if ($w -le 0) { throw "Fixture behind camera: $label" }
        $px=$area.X+$area.Width/2+$radius*($x*$data[0]+$y*$data[4]+$z*$data[8]+$data[12])/$w
        $py=$area.Y+$area.Height/2-$radius*($x*$data[1]+$y*$data[5]+$z*$data[9]+$data[13])/$w
        if ($slots) {
            # Legacy orthographic diagram, no active actors or GLBs in this
            # fixture. A blank pane that ignores camera edits must not pass.
            $px=$area.X+[Math]::Floor($area.Width/2)+$zoom*($c*$x-$s*$z)
            $py=$area.Y+[Math]::Floor($area.Height*0.59)+$zoom*(0.46*($s*$x+$c*$z)-0.89*$y)
        }
        if (!$bounds.ContainsKey($rgb)) {
            $bounds[$rgb]=@{rgb=('{0:X6}' -f $rgb);samples=0;minX=$px;maxX=$px;minY=$py;maxY=$py;
                left=1920;right=0;top=1080;bottom=0}
        }
        $b=$bounds[$rgb]
        $b.minX=[Math]::Min($b.minX,$px); $b.maxX=[Math]::Max($b.maxX,$px)
        $b.minY=[Math]::Min($b.minY,$py); $b.maxY=[Math]::Max($b.maxY,$py)
    }
    if ($bounds.Count -ne 4) { throw 'Expected four distinct material colors' }
    # Independently locate the complete visible footprint of every color.
    for ($y=$area.Y;$y -lt $area.Bottom;$y++) {
        for ($x=$area.X;$x -lt $area.Right;$x++) {
            $rgb=$bmp.GetPixel($x,$y).ToArgb() -band 0xFFFFFF
            if (!$bounds.ContainsKey($rgb)) { continue }
            $b=$bounds[$rgb]; $b.samples++
            if ($x -lt $b.left) { $b.left=$x }
            if ($x -gt $b.right) { $b.right=$x }
            if ($y -lt $b.top) { $b.top=$y }
            if ($y -gt $b.bottom) { $b.bottom=$y }
        }
    }
    foreach ($rgb in $bounds.Keys) {
        $b=$bounds[$rgb]
        $cx=[int][Math]::Floor(($b.minX+$b.maxX)/2)
        $cy=[int][Math]::Floor(($b.minY+$b.maxY)/2)
        for ($y=$cy-2;$y -le $cy+2;$y++) {
            for ($x=$cx-2;$x -le $cx+2;$x++) {
                if (!$area.Contains($x,$y) -or ($bmp.GetPixel($x,$y).ToArgb() -band 0xFFFFFF) -ne $rgb) {
                    throw "$label missing BE2 cube #$($b.rgb) at $x,$y"
                }
            }
        }
        # A projected corner can lie between samples. Compare against the
        # outer occupied pixel edges, with a two-pixel rasterization allowance.
        $err=@(($b.minX-$b.left),($b.minY-$b.top),($b.maxX-$b.right-1),($b.maxY-$b.bottom-1))
        $b.edgeError=($err | ForEach-Object { [Math]::Abs($_) } | Measure-Object -Maximum).Maximum
        if ($b.samples -lt 64 -or $b.edgeError -gt 2) { throw "$label mismatch: $($b | ConvertTo-Json -Compress)" }
    }
    return @($bounds.Values | Sort-Object rgb)
}
function PaneHash($bmp,$row) {
    $area=[Drawing.Rectangle]::new($row[0],$row[1],$row[2],$row[3])
    $bits=$bmp.LockBits($area,[Drawing.Imaging.ImageLockMode]::ReadOnly,[Drawing.Imaging.PixelFormat]::Format32bppArgb)
    try {
        $pitch=$area.Width*4
        $buf=[byte[]]::new($pitch*$area.Height)
        for ($y=0;$y -lt $area.Height;$y++) {
            [Runtime.InteropServices.Marshal]::Copy([IntPtr]::Add($bits.Scan0,$bits.Stride*$y),$buf,$pitch*$y,$pitch)
        }
        return [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($buf))
    } finally { $bmp.UnlockBits($bits) }
}
function GuidePixels($bmp,$row) {
    $x0,$y0,$width,$height=$row[4..7]
    $count=0
    for ($y=$y0+60;$y -lt $y0+$height-40;$y++) {
        for ($x=$x0;$x -lt $x0+$width;$x++) {
            $color=$bmp.GetPixel($x,$y).ToArgb() -band 0xFFFFFF
            if ($color -eq 0x70E5F5 -or $color -eq 0x549AAA -or $color -eq 0xD4FAFF) { $count++ }
        }
    }
    return $count
}
function Frames($before,$after) {
    Add-Type -AssemblyName System.Drawing
    $frames=[ordered]@{}
    $baseline='default','landscape','portrait','scaled'
    $edited='edited','edited-portrait'
    foreach ($line in (Get-Content -LiteralPath "$out/edit.log","$out/reopen.log")) {
        if ($line -notmatch '^Frame ([-a-z]+) ((?:\d+ ){11}\d+)$') { continue }
        $label=$Matches[1]
        $row=[int[]]($Matches[2].Split(' '))
        $area=Client $row
        $bmp=[Drawing.Bitmap]::new("$out/$label.bmp")
        try {
            if ($bmp.Width -ne 1920 -or $bmp.Height -ne 1080) { throw "Not Full HD: $label" }
            $bmp.Save("$out/$label.png",[Drawing.Imaging.ImageFormat]::Png)
            $result=[ordered]@{revision=$row[11];client=$area.ToString();gameHash=PaneHash $bmp $row}
            if ($label -in $baseline -or $label -eq 'slots') { $result.cubes=CheckProjection $label $bmp $area $before }
            if ($label -in $edited) { $result.cubes=CheckProjection $label $bmp $area $after }
            if ($label -in 'landscape','guided','cancelled') { $result.guides=GuidePixels $bmp $row }
            $frames.Add($label,$result)
        } finally { $bmp.Dispose() }
    }
    $frames | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath "$out/projection.json"
    foreach ($name in ($baseline+$edited+@('slots','saved-slots','guided','masked','invalid','cancelled','wider','shifted','undo','redo','saved','reopen','perspective','align-undo','aligned'))) {
        if (!$frames.Contains($name)) { throw "Missing evidence: $name" }
    }
    if (!$frames.Contains("ortho") -or $frames.ortho.gameHash -ne $frames.default.gameHash) {
        throw "Scene projection affected Game"
    }
    foreach ($name in 'guided','masked','invalid','cancelled','undo') {
        if ($frames[$name].gameHash -ne $frames.landscape.gameHash) { throw "Game affected by $name" }
    }
    foreach ($name in 'redo','saved','reopen','perspective','align-undo') {
        if ($frames[$name].gameHash -ne $frames.edited.gameHash) { throw "Game not restored by $name" }
    }
    if ($frames.perspective.revision -ne 0 -or $frames.aligned.revision -ne 1 -or $frames['align-undo'].revision -ne 0 -or
        $frames.aligned.gameHash -eq $frames.perspective.gameHash) {
        throw 'Expected one visible Align to Scene camera edit followed by one undo'
    }
    if ($frames.guided.guides -lt $frames.landscape.guides+40 -or $frames.cancelled.guides -ne $frames.landscape.guides) {
        throw 'Expected reversible frustum lines inside the Scene viewport'
    }
    if ($frames.slots.gameHash -ne $frames['saved-slots'].gameHash) { throw 'Camera edits leaked into Slots' }
    $hashes='slots','landscape','wider','shifted','edited' | ForEach-Object { $frames[$_].gameHash } | Sort-Object -Unique
    if ($hashes.Count -ne 5) { throw 'Expected distinct frames for Slots, camera, FOV, eye and target' }
}
Push-Location -LiteralPath $root
$oldWang=$env:WANG_EXE
try {
    $env:WANG_EXE=$Wang
    Invoke-BeBuildBin -Wang $Wang -Entry 'tests/ShotUi.wang' -OutDir "$out/bin" -Root (Split-Path $PSScriptRoot) -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300
    Copy-Item -Recurse -LiteralPath "$guiRoot/fonts/private" -Destination "$out/bin/fonts"
    & "$Engine/tools/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $app
    if ($LASTEXITCODE) { throw 'Cannot create disposable gameplay project' }
    foreach ($path in $app,"$app/assets",$scene) {
        if ((Get-Item -LiteralPath $path).LinkType) { throw 'Expected plain project files' }
    }
    [IO.File]::WriteAllText("$app/.editor-disposable",'shot-ui')
    $initial=@'
{
  "format":"be.scene/1",
  "camera":{"eye":[0, 6, 9], "target":[0, 0, 0], "fov":44},
  "sun":{"direction":[0,-1,0],"intensity":0,"ambient":1},
  "nodes":[
    {"id":1,"name":"Ruby","mesh":"cube","position":[-1.6,0.4,2],"scale":[0.85,0.85,0.85],"rgb":"DA375E","spin":false,"tint":false,"layer":0},
    {"id":2,"name":"Gold","mesh":"cube","position":[1.6,0.4,2],"scale":[0.85,0.85,0.85],"rgb":"E8B019"},
    {"id":3,"name":"Jade","mesh":"cube","position":[-1.6,0.4,-2],"scale":[0.85,0.85,0.85],"rgb":"3FDE60"},
    {"id":4,"name":"Sky","mesh":"cube","position":[1.6,0.4,-2],"scale":[0.85,0.85,0.85],"rgb":"4256F2"}
  ]
}
'@
    [IO.File]::WriteAllText($scene,$initial)
    $protected=ProtectedFiles
    $before=Cook $scene 'before'
    Probe edit
    $expected=$initial.Replace('"eye":[0, 6, 9]','"eye":[2, 6, 9]').Replace('"target":[0, 0, 0]','"target":[0, 1, 0]').Replace('"fov":44','"fov":58')
    $expectedHash=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($expected)))
    if ((ProtectedFiles) -cne $protected -or (Get-FileHash -LiteralPath $scene).Hash -cne $expectedHash) {
        throw 'Expected only eye.x, target.y and FOV tokens to change'
    }
    $after=Cook $scene 'after'
    Probe reopen
    if ((ProtectedFiles) -cne $protected -or (Get-FileHash -LiteralPath $scene).Hash -cne $expectedHash) {
        throw 'Reopen or cooking modified the project'
    }
    Frames $before $after
    'PASS: 1920x1080 WGL stopped Game, player BE2 projections, Scene guides, slot isolation, history, save, reopen and Align to Scene'
} finally {
    Pop-Location
    $env:WANG_EXE=$oldWang
}
