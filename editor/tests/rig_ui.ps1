#requires -Version 7.7
# HWND messages only; -Drag requires the test window to stay foreground.
param([switch]$Drag,[string]$Wang=$env:WANG_EXE,[string]$Engine="$PSScriptRoot/../..",[switch]$Mesh,[switch]$AllowForeground)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../../tools/resolve-gui.ps1"
$guiRoot=Get-BeGuiRoot
& "$PSScriptRoot/require-foreground.ps1" -AllowForeground:$AllowForeground
Set-StrictMode -Version Latest
if ($Drag -and $Mesh) { throw 'Run -Drag and -Mesh separately' }
$root=[IO.Path]::GetFullPath("$PSScriptRoot/..")
. "$PSScriptRoot/../tools/resolve-compiler.ps1"
$Wang=Resolve-EditorCompiler $Wang
$Engine=(Get-Item -LiteralPath $Engine).FullName
$out=[IO.Directory]::CreateDirectory("$root/build/rig-ui-$([guid]::NewGuid().ToString('N'))").FullName
"Evidence: $out"
$project="$out/骨骼 QA"
$assets="$project/assets"
function Snapshot {
    Get-ChildItem -LiteralPath $project -File -Recurse -Force | Sort-Object FullName | ForEach-Object {
        $rel=[IO.Path]::GetRelativePath($project,$_.FullName).Replace('\','/')
        if (!$rel.StartsWith('build/')) { "$rel $((Get-FileHash -LiteralPath $_.FullName).Hash)" }
    }
}
function New-MeshFixture {
    # Original pennant: a weighted fan between a rear pole and a front pin,
    # then a rigid triangular badge on the moving bone with reversed U.
    $atlas=@'
a.png
size: 384,256
pma: false
cloth
bounds: 32,32,320,160
pole
bounds: 32,208,32,32
pin
bounds: 80,208,32,32
arrow
bounds: 128,208,32,32
'@
    $rig=@'
{
  "skeleton":{"spine":"4.3.35"},
  "bones":[{"name":"root"},{"name":"tip","parent":"root","x":160}],
  "slots":[
    {"name":"pole","bone":"root","attachment":"pole"},
    {"name":"flag","bone":"root","attachment":"cloth"},
    {"name":"pin","bone":"root","attachment":"pin"},
    {"name":"badge","bone":"tip","attachment":"arrow"}
  ],
  "skins":[{"name":"default","attachments":{
    "pole":{"pole":{"x":-120,"width":12,"height":240}},
    "flag":{"cloth":{"type":"mesh","uvs":[0,0,1,0,1,1,0,1,0.5,0.5],
      "triangles":[0,1,4,1,2,4,2,3,4,3,0,4],
      "vertices":[1,0,-160,80,1, 1,1,0,80,1, 1,1,0,-80,1, 1,0,-160,-80,1,
                  2,0,0,0,0.75,1,-160,0,0.25]}},
    "pin":{"pin":{"x":-120,"width":32,"height":32}},
    "badge":{"arrow":{"type":"mesh","uvs":[1,0,0,0.5,1,1],"triangles":[0,1,2],
                      "vertices":[-56,36,-8,0,-56,-36]}}
  }}],
  "animations":{"lift":{"bones":{"tip":{"translate":[{"y":0},{"time":1,"y":128}]}}}}
}
'@
    $sheet=[Drawing.Bitmap]::new(384,256)
    $g=[Drawing.Graphics]::FromImage($sheet)
    function Fill($Rgb,$X,$Y,$W,$H) {
        $brush=[Drawing.SolidBrush]::new([Drawing.ColorTranslator]::FromHtml("#$Rgb"))
        try { $g.FillRectangle($brush,$X,$Y,$W,$H) } finally { $brush.Dispose() }
    }
    try {
        Fill '21E1EC' 32 32 160 80
        Fill 'FB37A7' 32 112 160 80
        Fill '775DDE' 192 32 160 80
        Fill '37A688' 192 112 160 80
        Fill 'FFF0BE' 189 40 6 44
        Fill 'FAC450' 180 100 24 24
        Fill '4264A4' 32 208 32 32
        Fill 'FFF0BE' 80 208 32 32
        Fill 'FAC450' 128 208 16 32
        Fill 'FFF0BE' 144 208 16 32
        $sheet.Save("$assets/a.png",[Drawing.Imaging.ImageFormat]::Png)
    } finally { $g.Dispose();$sheet.Dispose() }
    $badIndex=$rig.Replace('"triangles":[0,1,4','"triangles":[0,1,5')
    $overflow=$rig.Replace('"translate":','"scale":[{"time":0.9,"y":1},{"time":1,"y":1000000}],"translate":')
    foreach ($id in 'a','b','c','d') {
        $json=switch ($id) { 'b' { $badIndex } 'd' { $overflow } default { $rig } }
        $sheetText=($id -eq 'c') ? $atlas.Replace('arrow','missing') : $atlas
        [IO.File]::WriteAllText("$assets/$id.spine.json",$json)
        [IO.File]::WriteAllText("$assets/$id.atlas",$sheetText)
    }
}
function Read-MeshSamples($Image,$Name) {
    $Lift=($Name -eq 'canvas') ? 0 : 128
    # Bind bounds [-160,160] x [-120,120]. Check known material points in
    # the full-size readback, not coordinates returned by the renderer.
    function Sample($Label,[double]$X,[double]$Y,$Expected) {
        $scale=674*0.68/320
        if ($Name -eq 'world') {
            $depth=$X*[Math]::Sin(0.45)
            $scale/=1+($depth*[Math]::Cos(0.18)-$Y*[Math]::Sin(0.18))/960
            $X*=[Math]::Cos(0.45)
            $Y=$Y*[Math]::Cos(0.18)+$depth*[Math]::Sin(0.18)
        }
        $px=[int](960+$scale*$X);$py=[int](495-$scale*$Y)
        $rgb=$Image.GetPixel($px,$py).ToArgb() -band 0xffffff
        [ordered]@{label=$Label;x=$px;y=$py;expected=$Expected;actual=$rgb.ToString('X6')}
    }
    if ($Name -eq 'weights') {
        Sample 'tip 25%' 0 32 '6F90C0'
        Sample 'tip 100%' 160 208 'FFC030'
        return
    }
    Sample 'pole' -120 -100 '4264A4'
    Sample 'cloth over pole' -120 (48+$Lift/16) '21E1EC'
    Sample 'pin over cloth' -120 0 'FFF0BE'
    Sample 'bottom left' -80 (-40+$Lift/8) 'FB37A7'
    Sample 'top right' 80 (40+5*$Lift/8) '775DDE'
    Sample 'bottom right' 80 (-40+5*$Lift/8) '37A688'
    Sample 'weighted center' 0 ($Lift/4) 'FAC450'
    # UV=(0.5,0.1) on the six-texel stripe. Affine interpolation in World
    # shifts it away from x=960 despite the correct projected silhouette.
    Sample 'stripe' 0 (64+0.45*$Lift) 'FFF0BE'
    Sample 'reversed U right' 112 $Lift 'FFF0BE'
    Sample 'reversed U left' 140 $Lift 'FAC450'
    Sample 'outside triangle' 140 (22+$Lift) '775DDE'
}
function Check-Frame([string]$Name){
    $bmp=[Drawing.Bitmap]::new("$out/$Name.bmp")
    try {
        if ($bmp.Width -ne 1920 -or $bmp.Height -ne 1080) { throw 'Expected Full HD native capture' }
        $bmp.Save("$out/$Name.png",[Drawing.Imaging.ImageFormat]::Png)
        $area=[Drawing.Rectangle]::new(460,158,1000,674)
        $lock=$bmp.LockBits($area,[Drawing.Imaging.ImageLockMode]::ReadOnly,[Drawing.Imaging.PixelFormat]::Format32bppArgb)
        try {
            $pixels=[byte[]]::new($area.Width*$area.Height*4)
            for ($y=0;$y -lt $area.Height;$y++) {
                [Runtime.InteropServices.Marshal]::Copy([IntPtr]::Add($lock.Scan0,$y*$lock.Stride),$pixels,$y*4000,4000)
            }
        } finally { $bmp.UnlockBits($lock) }
        $pink=0;$rows=0;$cyan=0;$gold=0;$edges=0
        for ($i=0;$i -lt $pixels.Length;$i+=4) {
            $r=$pixels[$i+2];$g=$pixels[$i+1];$b=$pixels[$i]
            if ($r -gt 228 -and $g -lt 90 -and $b -gt 146) { $pink++;$rows+=[math]::Floor($i/4000) }
            if ($r -lt 65 -and $g -gt 183 -and $b -gt 185) { $cyan++ }
            if ($r -gt 225 -and $g -gt 155 -and $b -lt 110) { $gold++ }
            if ($r -eq 81 -and $g -eq 203 -and $b -eq 230) { $edges++ }
        }
        $frame=[ordered]@{sha256=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($pixels))
            pink=$pink;cyan=$cyan;gold=$gold}
        if (!$Mesh) { $frame.handY=($pink ? ($rows/$pink) : -1) }
        else {
            $frame.edges=$edges
            if ($Name -in 'canvas','raised','world','restored','weights') {
                $frame.samples=@(Read-MeshSamples $bmp $Name)
            }
        }
        $frame
    } finally { $bmp.Dispose() }
}
function New-RegionFixture {
    & "$PSScriptRoot/rig_fixture.ps1" -Project $project
    $atlas=[IO.File]::ReadAllText("$assets/a.atlas")
    foreach ($id in 'b','c','d','e','f','g','h','i') {
        [IO.File]::Copy("$assets/a.spine.json","$assets/$id.spine.json")
    }
    [IO.File]::WriteAllText("$assets/c.spine.json",('['*300)+(']'*300))
    [IO.File]::WriteAllText("$assets/d.atlas",$atlas.Replace('a.png','../a.png'))
    [IO.File]::WriteAllText("$assets/e.atlas",$atlas.Replace('a.png','absent.png'))
    [IO.File]::WriteAllText("$assets/f.atlas",'')
    [IO.File]::WriteAllText("$assets/g.spine.json",' '*131073)
    [IO.File]::WriteAllBytes("$assets/h.spine.json",[byte[]](0x80,0xff,0x80))
    $null=New-Item -ItemType HardLink -Path "$out/not-owned-by-project" -Target "$assets/i.spine.json"
}
$previous=$env:LOCALAPPDATA
$env:LOCALAPPDATA=[IO.Directory]::CreateDirectory("$out/local").FullName
Push-Location -LiteralPath $root
try {
    Add-Type -AssemblyName System.Drawing
    Invoke-BeBuildBin -Wang $Wang -Entry 'tests/DamageUi.wang' -OutDir "$out/bin" -Root (Split-Path $PSScriptRoot) -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300
    Copy-Item -Recurse -LiteralPath "$guiRoot/fonts/private" -Destination "$out/bin/fonts"
    $null=& "$Engine/tools/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $project
    [IO.File]::WriteAllText("$project/.editor-disposable",'yes')
    if ($Mesh) {
        New-MeshFixture
        $mode='rig-mesh'
        $names='canvas','raised','world','grid','restored','wire','weights','unwired','index','binding','before-overflow','overflow','reloaded','selected'
    } else {
        New-RegionFixture
        $mode=$Drag ? 'rig-drag' : 'rig'
        $names='canvas','salute','world','bones','grid','restored','no-atlas','selected'
    }
    $before=@(Snapshot)
    & "$out/bin/BlackEngine-Editor.exe" $project $Engine $out $mode | Tee-Object -FilePath "$out/ui.log" | Out-Host
    if ($LASTEXITCODE -or !(Select-String -LiteralPath "$out/ui.log" -SimpleMatch 'Rig UI PASS')) { throw 'Rig UI failed' }
    if (Compare-Object $before @(Snapshot)) { throw 'Project changed during read-only preview' }
    $result=[ordered]@{}
    foreach ($name in $names) {
        $result[$name]=Check-Frame $name
    }
    $result | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath "$out/frames.json"
    if ($Mesh) {
        foreach ($name in 'canvas','raised','world','restored','weights') {
            foreach ($sample in $result[$name].samples) {
                if ($sample.actual -ne $sample.expected) { throw "$name mismatch: $($sample | ConvertTo-Json -Compress)" }
            }
        }
        foreach ($name in 'grid','index','binding','overflow') {
            $frame=$result[$name]
            if ($frame.pink -or $frame.cyan -or $frame.gold -or $frame.edges) { throw "Stale artwork: $name" }
        }
        if ($result.wire.edges -lt 800 -or $result.weights.edges -lt 800 -or
            $result.restored.sha256 -cne $result.unwired.sha256) { throw 'Wrong wire overlay or toggle drift' }
        if ($result.raised.sha256 -cne $result.restored.sha256 -or
            $result['before-overflow'].sha256 -cne $result.reloaded.sha256 -or
            !$result.reloaded.pink -or !$result.reloaded.cyan) { throw 'Pose or reload drift' }
        "PASS $mode native HWND, weighted motion, rigid triangle, UV, slot order, perspective, wire, weights, error cleanup and reload: $out"
        return
    }
    foreach ($name in 'canvas','salute','world','bones','restored') {
        $frame=$result[$name]
        if ($frame.pink -lt 80 -or $frame.cyan -lt 150 -or $frame.gold -lt 80) { throw "Missing artwork in $name" }
    }
    if ($result.canvas.handY-$result.salute.handY -lt 30) { throw 'Animation did not raise the hand' }
    if ($result.grid.pink -or $result['no-atlas'].pink -or $result.salute.sha256 -cne $result.restored.sha256 -or
        $result.world.sha256 -ceq $result.salute.sha256 -or $result.bones.sha256 -ceq $result.world.sha256) {
        throw 'Wrong view, stale texture, overlay or temporal drift'
    }
    "PASS $mode native HWND, atlas GPU colors, hand displacement and exact Canvas restore: $out"
} finally { Pop-Location; $env:LOCALAPPDATA=$previous }
