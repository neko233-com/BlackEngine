#requires -Version 7.5
# Original "Pip" fixture. Test-only: no project code, fonts or external images.
param([Parameter(Mandatory)][string]$Project)
$ErrorActionPreference = 'Stop'
$projectDir = Get-Item -Force -LiteralPath $Project
$assets = Get-Item -Force -LiteralPath (Join-Path $projectDir.FullName 'assets')
$marker = Get-Item -Force -LiteralPath (Join-Path $projectDir.FullName '.editor-disposable')
if (!$projectDir.PSIsContainer -or !$assets.PSIsContainer -or $marker.PSIsContainer) {
    throw 'Expected disposable project with assets/ and .editor-disposable'
}
foreach ($item in $projectDir,$assets,$marker) {
    if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Fixture rejects links' }
}
foreach ($name in 'a.spine.json','a.atlas','a.png') {
    if (Test-Path -LiteralPath (Join-Path $assets.FullName $name)) { throw "Refusing to replace $name" }
}
function Write-Asset([string]$Name,[byte[]]$Bytes) {
    $file = [IO.File]::Open((Join-Path $assets.FullName $Name),'CreateNew','Write','None')
    try { $file.Write($Bytes,0,$Bytes.Length) } finally { $file.Dispose() }
}

Add-Type -AssemblyName System.Drawing
$sheet = [Drawing.Bitmap]::new(512,384,[Drawing.Imaging.PixelFormat]::Format32bppArgb)
$g = [Drawing.Graphics]::FromImage($sheet)
$g.SmoothingMode = 'AntiAlias'
$g.Clear([Drawing.Color]::Transparent)
$png = [IO.MemoryStream]::new()
$brushes = @{}
function Paint([string]$Color) {
    if (!$brushes.ContainsKey($Color)) {
        $brushes[$Color] = [Drawing.SolidBrush]::new([Drawing.ColorTranslator]::FromHtml("#$Color"))
    }
    $brushes[$Color]
}
function Disc($Color,$X,$Y,$Size) {
    $g.FillEllipse((Paint $Color),$X,$Y,$Size,$Size)
}
function Tile($Color,$X,$Y,$W,$H,$Radius) {
    $d = 2*$Radius
    $path = [Drawing.Drawing2D.GraphicsPath]::new()
    try {
        $path.AddArc($X,$Y,$d,$d,180,90)
        $path.AddArc(($X+$W-$d),$Y,$d,$d,270,90)
        $path.AddArc(($X+$W-$d),($Y+$H-$d),$d,$d,0,90)
        $path.AddArc($X,($Y+$H-$d),$d,$d,90,90)
        $path.CloseFigure()
        $g.FillPath((Paint $Color),$path)
    } finally { $path.Dispose() }
}
function Spark($Color,$X,$Y,$R) {
    $points = [Drawing.PointF[]]::new(8)
    for ($i=0; $i -lt 8; $i++) {
        $r1 = if ($i%2) { $R*0.39 } else { $R }
        $angle = $i*[Math]::PI/4
        $points[$i] = [Drawing.PointF]::new(($X+$r1*[Math]::Cos($angle)),($Y+$r1*[Math]::Sin($angle)))
    }
    $g.FillPolygon((Paint $Color),$points)
}
$regions = [ordered]@{}
function Region($Name,$X,$Y,$W,$H) {
    $g.ResetTransform()
    $g.TranslateTransform($X,$Y)
    $regions[$Name] = [ordered]@{x=$X;y=$Y;w=$W;h=$H}
}
$ink='10223E';$blue='147790';$aqua='22DFE3';$ice='B1FCF2'
$gold='FFC547';$paper='FFFAE3';$coral='FF744A';$pink='FF2EB5'
try {
    Region head 4 4 236 144
    # Earpieces, enamel helmet and soft visor.
    Tile $ink 1 47 234 60 22
    Tile $gold 6 53 224 47 16
    Tile $ink 15 2 206 140 52
    Tile $blue 21 8 194 128 46
    Tile $aqua 21 8 194 117 46
    Tile $ice 64 14 106 7 3
    Tile $ink 33 28 170 88 39
    Tile '1C395F' 43 35 150 37 18
    foreach ($x in 71,143) {
        Tile $paper $x 48 22 38 11
        Tile $aqua $x 69 22 18 9
        Disc $paper ($x+3) 49 11
        Tile $coral ($x-7) 90 34 7 3
    }
    $pen = [Drawing.Pen]::new((Paint $paper),4)
    try { $g.DrawArc($pen,106,77,24,16,0,180) } finally { $pen.Dispose() }
    Spark $ice 180 44 6

    Region coat 248 4 166 134
    Tile $ink 5 4 156 126 42
    Tile $blue 11 10 144 114 38
    Tile $paper 11 10 144 101 38
    Tile 'CEDFE5' 15 22 136 24 12
    Disc $ink 50 37 66
    Disc '6A4BD1' 56 43 54
    Spark $gold 83 70 24
    Spark $paper 83 70 11
    foreach ($x in 27,121) {
        Tile $blue $x 68 18 5 2
        Tile $blue $x 77 18 5 2
    }

    Region hat 4 156 162 96
    Tile $ink 24 2 114 81 16
    Tile '5940A7' 30 8 102 68 11
    Tile '8364ED' 30 8 90 58 11
    Tile 'BCA3FF' 39 15 60 6 3
    Tile $gold 30 43 102 25 4
    Tile $ink 2 64 158 29 14
    Tile '7851DA' 8 70 146 16 8
    Disc $ink 80 35 36
    Spark $paper 98 53 15

    Region beacon 174 156 48 96
    Tile $ink 16 28 16 66 8
    Tile $paper 21 30 6 60 3
    Disc $ink 2 2 44
    Disc $coral 7 7 34
    Disc $gold 9 8 26
    Disc $paper 13 12 10

    Region arm 230 156 140 60
    Tile $ink 5 10 132 40 19
    Tile '557091' 10 16 122 28 13
    foreach ($x in 38,60,82,104) { Tile $ink $x 13 6 34 3 }
    Tile $ice 36 19 80 4 2
    Disc $ink 2 2 56
    Disc $gold 8 8 44
    Disc $coral 18 18 24
    Disc $paper 20 20 9

    # Only the right mitten uses magenta; its Y centroid distinguishes
    # salute(0) from salute(0.5) even with the joint overlay turned on.
    foreach ($hand in 'left','right') {
        if ($hand -eq 'left') {
            Region left 110 264 96 96
            $fill=$coral; $shade='C73D34'
        } else {
            Region right 382 156 96 96
            $fill=$pink; $shade='BB247D'
        }
        Disc $ink 17 15 78
        Disc $shade 22 20 68
        Disc $fill 22 20 63
        Disc $ink 22 3 37
        Disc $fill 27 8 27
        Tile $fill 29 23 29 35 12
        Tile $ink 2 24 23 61 10
        Tile $paper 8 29 11 51 5
        Spark $paper 65 39 11
    }

    Region shoe 4 264 94 72
    Tile $ink 24 1 46 40 14
    Tile $blue 30 6 34 31 10
    Tile $ink 2 19 90 51 19
    Tile $aqua 8 25 78 37 14
    Tile $ice 19 31 43 6 3
    Tile $blue 8 52 78 11 5
    $sheet.Save($png,[Drawing.Imaging.ImageFormat]::Png)
    $pixels = $png.ToArray()
} finally {
    $png.Dispose()
    foreach ($brush in $brushes.Values) { $brush.Dispose() }
    $g.Dispose();$sheet.Dispose()
}

$atlas = [Text.StringBuilder]::new("a.png`nsize: 512,384`npma: false`nfilter: Linear,Linear`n")
foreach ($entry in $regions.GetEnumerator()) {
    $r = $entry.Value
    [void]$atlas.Append("$($entry.Key)`nbounds: $($r.x),$($r.y),$($r.w),$($r.h)`n")
}
$attachments = [ordered]@{}
function Slot([string]$Bone,[string]$Region,[int]$X=0) {
    $r = $regions[$Region]
    $images = [ordered]@{}
    $images[$Region] = [ordered]@{x=$X;width=$r.w;height=$r.h}
    $attachments[$Bone] = $images
    [ordered]@{name=$Bone;bone=$Bone;attachment=$Region}
}
$slots = @(
    Slot 'bootL' 'shoe'
    Slot 'bootR' 'shoe'
    Slot 'armL' 'arm' 42
    Slot 'armR' 'arm' 42
    Slot 'gloveL' 'left'
    Slot 'gloveR' 'right'
    Slot 'torso' 'coat'
    Slot 'antenna' 'beacon'
    Slot 'head' 'head'
    Slot 'topHat' 'hat'
)
$rig = [ordered]@{
    skeleton = [ordered]@{ spine='4.3.35';width=460;height=390 }
    bones = @(
        @{ name='root';y=-48 }
        @{ name='torso';parent='root';y=48 }
        @{ name='head';parent='torso';y=111 }
        @{ name='topHat';parent='head';x=-29;y=98;rotation=8 }
        @{ name='antenna';parent='head';x=72;y=85;rotation=-14 }
        @{ name='armL';parent='torso';x=-72;y=14;rotation=-137 }
        @{ name='gloveL';parent='armL';x=128 }
        @{ name='armR';parent='torso';x=72;y=14;rotation=-49 }
        @{ name='gloveR';parent='armR';x=128 }
        @{ name='bootL';parent='root';x=-47;y=-30 }
        @{ name='bootR';parent='root';x=47;y=-30 }
    )
    slots = $slots
    skins = @([ordered]@{name='default';attachments=$attachments})
    # Translation and rotation keys are offsets from the local setup pose.
    animations = [ordered]@{
        salute = @{ bones = @{
            armR=@{rotate=@(@{value=0},@{time=0.3;value=72},@{time=0.5;value=97},@{time=0.7;value=73},@{time=1;value=0})}
            gloveR=@{rotate=@(@{value=0},@{time=0.3;value=42},@{time=0.5;value=9},@{time=0.7;value=42},@{time=1;value=0})}
            head=@{rotate=@(@{value=0},@{time=0.5;value=9},@{time=1;value=0})}
            antenna=@{rotate=@(@{value=0},@{time=0.5;value=10},@{time=1;value=0})}
        }}
        sway = @{ bones = @{
            torso=@{translate=@(@{x=-22;y=0},@{time=0.5;x=22;y=8},@{time=1;x=-22;y=0})
                rotate=@(@{value=12},@{time=0.5;value=-12},@{time=1;value=12})}
            armL=@{rotate=@(@{value=-48},@{time=0.5;value=17},@{time=1;value=-48})}
            armR=@{rotate=@(@{value=-11},@{time=0.5;value=54},@{time=1;value=-11})}
            topHat=@{rotate=@(@{value=-13},@{time=0.5;value=9},@{time=1;value=-13})}
        }}
    }
}
$json = ConvertTo-Json -InputObject $rig -Depth 16 -Compress
Write-Asset 'a.png' $pixels
Write-Asset 'a.atlas' ([Text.Encoding]::UTF8.GetBytes($atlas.ToString()))
Write-Asset 'a.spine.json' ([Text.Encoding]::UTF8.GetBytes($json))
