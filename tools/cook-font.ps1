#requires -Version 7.5
# Offline asset compiler. Only the portable alpha atlas and OFL notice ship.
using namespace System.IO
using namespace System.Text
using namespace System.Collections.Generic
using namespace System.Windows.Media
using namespace System.Windows.Media.Imaging
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string[]]$Corpus,
    [Parameter(Mandatory)][string]$OutDir,
    [ValidateSet('Sans','Serif')][string]$Family='Sans',
    [ValidateRange(8,96)][int]$Size=32,
    [switch]$Ascii
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
if (!$IsWindows -or [Threading.Thread]::CurrentThread.ApartmentState -ne 'STA') {
    throw 'Font cooking requires Windows pwsh -STA. Players do not need this build dependency.'
}
Add-Type -AssemblyName PresentationCore
$dest=[Path]::TrimEndingDirectorySeparator($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutDir))
if ([Path]::Exists($dest)) { throw 'Output already exists; choose a new directory' }
$parent=[DirectoryInfo]::new([Path]::GetDirectoryName($dest))
for ($dir=$parent; $null -ne $dir; $dir=$dir.Parent) {
    if ($dir.Exists -and $dir.Attributes -band [FileAttributes]::ReparsePoint) { throw 'Linked output ancestor' }
}
if ($Family -eq 'Sans') {
    $face='Noto Sans SC'
    $fontHash='D45F67F0A7C0CA3F256950777CE6A61CC7CE5F9696D02900CBBAAC25F8AA7D16'
    $licenseHash='92C343F7E7CAEBFF8BACE350BC091B79755F4D0C8B70BB0DF21570A1828917B8'
} else {
    $face='Noto Serif SC'
    $fontHash='C358A69DE3DF5F423A8946A7B03E3126FB6BA116F1130A463455B4E39E1F0742'
    $licenseHash='F7933A8D153874EB029B1B74EB9BAA002543CABFD4E3388BE5F9158055468D71'
}
$stem=$face.Replace(' ','')
$fontRoot="$PSScriptRoot/../packages/wang-gui/fonts"
$ttf=Get-Item -LiteralPath "$fontRoot/$stem-Regular.ttf"
$license=Get-Item -LiteralPath "$fontRoot/OFL-$stem.txt"
if ($ttf.LinkType -or $license.LinkType -or (Get-FileHash -LiteralPath $ttf.FullName).Hash -cne $fontHash -or
    (Get-FileHash -LiteralPath $license.FullName).Hash -cne $licenseHash) { throw 'Font or OFL license mismatch' }

$utf8=[UTF8Encoding]::new($false,$true)
$codes=[SortedSet[int]]::new()
[void]$codes.Add(32)
[void]$codes.Add(63)
if ($Ascii) { $codes.UnionWith([int[]](32..126)) }
if ($Corpus.Count -lt 1 -or $Corpus.Count -gt 64) { throw 'Expected 1..64 input files' }
$total=0L
foreach ($path in $Corpus) {
    $file=Get-Item -LiteralPath $path
    if ($file.PSIsContainer -or $file.LinkType -or $file.FullName.StartsWith('\\')) { throw 'Expected local corpus file' }
    $total+=$file.Length
    if ($total -gt 8388608) { throw 'Corpus exceeds 8 MiB' }
    $data=[File]::ReadAllBytes($file.FullName)
    if ($data.Length -ne $file.Length) { throw 'Corpus changed while reading' }
    $text=$utf8.GetString($data)
    for ($i=0;$i -lt $text.Length;++$i) {
        $code=[char]::ConvertToUtf32($text,$i)
        if ($code -eq 65279 -and $i -eq 0) { continue }
        if ($code -eq 9 -or $code -eq 10 -or $code -eq 13) { continue }
        if ($code -lt 32 -or ($code -ge 127 -and $code -le 159) -or $code -eq 65279) {
            throw ('Forbidden control U+{0:X4}' -f $code)
        }
        if ($code -gt 65535) { ++$i }
        [void]$codes.Add($code)
        if ($codes.Count -gt 16384) { throw 'Too many unique glyphs' }
    }
}
# File URI, not a family lookup: do not silently substitute an installed VF.
$font=[GlyphTypeface]::new([uri]$ttf.FullName)
$baseline=[int][Math]::Ceiling($font.Baseline*$Size)
$line=[int][Math]::Ceiling($font.Height*$Size)
if ($line -gt 256 -or $baseline -lt 1 -or $baseline -gt $line) { throw 'Bad vertical metrics' }
$glyphs=[List[object]]::new()
$area=0L
$widest=0
foreach ($code in $codes) {
    $id=$font.CharacterToGlyphMap[$code]
    if (!$id) { throw ('Missing glyph U+{0:X4} in {1}' -f $code,$face) }
    $advance=[int][Math]::Round($font.AdvanceWidths[$id]*$Size,[MidpointRounding]::AwayFromZero)
    $shape=$font.GetGlyphOutline($id,$Size,$Size)
    $rect=$shape.Bounds
    $x=$y=$w=$h=0
    if (!$rect.IsEmpty -and $rect.Width -gt 0 -and $rect.Height -gt 0) {
        $x=[int][Math]::Floor($rect.Left)
        $y=[int][Math]::Floor($rect.Top)
        $w=[int][Math]::Ceiling($rect.Right)-$x
        $h=[int][Math]::Ceiling($rect.Bottom)-$y
        $y+=$baseline
        $area+=($w+2)*($h+2)
        $widest=[Math]::Max($widest,$w+2)
    }
    if ($advance -lt 0 -or $advance -gt 256 -or $w -gt 512 -or $h -gt 512 -or
        [Math]::Abs($x) -gt 256 -or [Math]::Abs($y) -gt 256 -or
        ($code -eq 32 -and ($w -ne 0 -or $advance -eq 0)) -or ($code -eq 63 -and !$w)) { throw 'Invalid glyph metrics' }
    if ($area -gt 4096*4096) { throw 'Atlas exceeds 4096x4096' }
    $glyphs.Add([pscustomobject]@{code=$code;x=0;y=0;w=$w;h=$h;dx=$x;dy=$y;advance=$advance;shape=$shape})
}
# Sort shelves by descending height, independent of input order. Metrics stay
# in code point order. Two neighboring rectangles each have a 1px border.
$order=@($glyphs | Where-Object w -gt 0 | Sort-Object @{Expression='h';Descending=$true},code)
$width=[Math]::Max($widest,[int][Math]::Ceiling([Math]::Sqrt($area)))
while ($true) {
    $left=$top=$row=0
    foreach ($g in $order) {
        if ($left+$g.w+2 -gt $width) { $left=0; $top+=$row; $row=0 }
        $g.x=$left+1
        $g.y=$top+1
        $left+=$g.w+2
        $row=[Math]::Max($row,$g.h+2)
    }
    $height=$top+$row
    if ($height -le 4096) { break }
    if ($width -eq 4096) { throw 'Atlas exceeds 4096x4096' }
    $width=[Math]::Min(4096,$width*2)
}
$visual=[DrawingVisual]::new()
$draw=$visual.RenderOpen()
try {
    $draw.DrawRectangle([Brushes]::Black,$null,[Windows.Rect]::new(0,0,$width,$height))
    foreach ($g in $order) {
        $draw.PushTransform([TranslateTransform]::new($g.x-$g.dx,$g.y-$g.dy+$baseline))
        $draw.DrawGeometry([Brushes]::White,$null,$g.shape)
        $draw.Pop()
    }
} finally { $draw.Close() }
$target=[RenderTargetBitmap]::new($width,$height,96,96,[PixelFormats]::Pbgra32)
$target.Render($visual)
$gray=[FormatConvertedBitmap]::new($target,[PixelFormats]::Gray8,$null,0)
$pixels=[byte[]]::new($width*$height)
$gray.CopyPixels($pixels,$width,0)
if (![Array]::Exists($pixels,[Predicate[byte]]{param($v) $v -gt 0})) { throw 'Empty raster' }

[void]$parent.Create()
$stage=Join-Path $parent.FullName ('.befont-'+[guid]::NewGuid().ToString('N'))
[void][Directory]::CreateDirectory($stage)
try {
    $path=Join-Path $stage 'font.befont'
    $stream=[StreamWriter]::new($path,$false,$utf8)
    $tab=[char]9
    $lf=[char]10
    try {
        $stream.Write((@('BEF1',$Size,$width,$height,$line,$baseline,$glyphs.Count) -join $tab))
        foreach ($g in $glyphs) {
            $stream.Write($lf)
            $stream.Write((@([char]::ConvertFromUtf32($g.code),$g.x,$g.y,$g.w,$g.h,$g.dx,$g.dy,$g.advance) -join $tab))
        }
        for ($y=0;$y -lt $height;++$y) {
            $stream.Write($lf)
            $stream.Write([Convert]::ToHexStringLower($pixels,$y*$width,$width))
        }
    } finally { $stream.Dispose() }
    $notice=Join-Path $stage $license.Name
    [File]::Copy($license.FullName,$notice)
    if ((Get-FileHash -LiteralPath $notice).Hash -cne $licenseHash) { throw 'License changed' }
    $meta=[ordered]@{
        format='BEF1';family=$face;size=$Size;width=$width;height=$height;lineHeight=$line;baseline=$baseline
        glyphs=$glyphs.Count;source=$ttf.Name;sourceSha256=$fontHash;license=$license.Name;licenseSha256=$licenseHash
        atlas='font.befont';sha256=(Get-FileHash -LiteralPath $path).Hash;bytes=([FileInfo]::new($path)).Length
    }
    [File]::WriteAllText("$stage/font.json",($meta|ConvertTo-Json),$utf8)
    [Directory]::Move($stage,$dest)
    $meta|ConvertTo-Json -Compress
} finally {
    if ([Directory]::Exists($stage)) {
        foreach ($name in 'font.befont','font.json',$license.Name) { [File]::Delete((Join-Path $stage $name)) }
        [Directory]::Delete($stage)
    }
}
