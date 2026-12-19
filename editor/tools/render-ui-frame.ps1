#requires -Version 7.5
# Replay flat Wang GUI commands to a memory bitmap. No HWND, screen/DC capture,
# native player, project code or system font registration. Not a GPU readback.
param(
    [Parameter(Mandatory)][string]$Trace,
    [Parameter(Mandatory)][string]$Output,
    [switch]$ContractFonts
)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../../tools/resolve-gui.ps1"
if (!$IsWindows) {
    $node=(Get-Command node -ErrorAction SilentlyContinue | Select-Object -First 1)
    if (!$node) { throw 'Missing Node.js for cross-platform UI frame replay' }
    $source=Get-Item -LiteralPath $Trace
    if ($source.PSIsContainer -or $source.LinkType -or $source.Length -gt 64MB) {throw 'Expected a regular trace file up to 64 MiB'}
    $path=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Output)
    if ([IO.Path]::GetExtension($path) -ine '.png' -or (Test-Path -LiteralPath $path)) {throw 'Use a fresh .png output path'}
    $argsList=@("$PSScriptRoot/render-ui-frame.mjs",$source.FullName,$path)
    if ($ContractFonts) {$argsList+='-ContractFonts'}
    & $node.Source @argsList
    if ($LASTEXITCODE -ne 0) {throw "Cross-platform UI frame replay failed (exit $LASTEXITCODE)"}
    return
}
Add-Type -AssemblyName System.Drawing

$source=Get-Item -LiteralPath $Trace
if ($source.PSIsContainer -or $source.LinkType -or $source.Length -gt 64MB) {throw 'Expected a regular trace file up to 64 MiB'}
$path=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Output)
if ([IO.Path]::GetExtension($path) -ine '.png' -or (Test-Path -LiteralPath $path)) {throw 'Use a fresh .png output path'}

# Standard verification always requires private faces. An explicit contract
# replay can exercise layout with system fonts while the private package is absent.
$private=[Drawing.Text.PrivateFontCollection]::new()
$faces=@{}
$fonts=@{}
$canvas=$g=$brush=$pen=$format=$null
$lineNumber=0
try {
    if ($ContractFonts) {
        $faces['BlackEngine Sans']=[Drawing.FontFamily]::new('Microsoft YaHei UI')
        $faces['BlackEngine Serif']=[Drawing.FontFamily]::new('SimSun')
    } else {
        $fontDir=Join-Path (Get-BeGuiRoot) 'fonts/private'
        $manifest=Get-Content -LiteralPath "$fontDir/manifest.json" -Raw | ConvertFrom-Json
        foreach ($file in 'NotoSansSC-Regular.ttf','NotoSerifSC-Regular.ttf') {
            $ttf=Get-Item -LiteralPath (Join-Path $fontDir $file)
            $record=@($manifest | Where-Object file -CEQ $file)
            if ($ttf.LinkType -or $record.Count -ne 1 -or (Get-FileHash -LiteralPath $ttf.FullName).Hash -ine $record[0].sha256) {
                throw "Unexpected private font: $file"
            }
            $private.AddFontFile($ttf.FullName)
        }
        foreach ($family in $private.Families) { $faces[$family.Name]=$family }
    }
    foreach ($name in 'BlackEngine Sans','BlackEngine Serif') {
        if (!$faces.ContainsKey($name)) {throw "Missing private family: $name"}
        foreach ($px in 14,16) {
            $fonts["$name/$px"]=[Drawing.Font]::new($faces[$name],[single]$px,[Drawing.FontStyle]::Regular,[Drawing.GraphicsUnit]::Pixel)
        }
    }
    # Neither system text face contains the pencil glyph on Windows.
    # Use the installed symbol face only for standalone dingbat icons.
    if ($ContractFonts) {
        $faces['Symbols']=[Drawing.FontFamily]::new('Segoe UI Symbol')
        foreach ($px in 14,16) {
            $fonts["Symbols/$px"]=[Drawing.Font]::new($faces['Symbols'],[single]$px,[Drawing.FontStyle]::Regular,[Drawing.GraphicsUnit]::Pixel)
        }
    }
    $font=$fonts['BlackEngine Sans/14']
    $format=[Drawing.StringFormat]::GenericTypographic
    $format.FormatFlags=[Drawing.StringFormatFlags]::NoWrap -bor [Drawing.StringFormatFlags]::NoFontFallback
    $format.LineAlignment=[Drawing.StringAlignment]::Center
    $format.Trimming=[Drawing.StringTrimming]::EllipsisCharacter
    $pen=[Drawing.Pen]::new([Drawing.Color]::Black)
    $brush=[Drawing.SolidBrush]::new([Drawing.Color]::Black)
    $counts=[ordered]@{box=0;tri=0;line=0;text=0;clip=0;font=0;sprite=0}
    $arity=@{size=3;box=6;tri=8;line=6;text=8;clip=5;font=3;sprite=6}
    $values=[int[]]::new(8)
    $points=[Drawing.Point[]]::new(3)
    $utf8=[Text.UTF8Encoding]::new($false,$true)
    foreach ($row in [IO.File]::ReadLines($source.FullName,$utf8)) {
        $lineNumber++
        if ($row.Length -gt 65536 -or $lineNumber -gt 1000000) {throw 'Frame command limit exceeded'}
        $p=$row.Split([char]9,8,[StringSplitOptions]::None)
        $op=$p[0]
        if (!$arity.ContainsKey($op) -or $p.Length -ne $arity[$op]) {throw 'Unexpected frame command or field count'}
        if (($op -ceq 'size') -ne ($lineNumber -eq 1)) {throw 'Expected exactly one leading size record'}
        if ($op -ceq 'font') {
            if ($p[1] -cnotin 'BlackEngine Sans','BlackEngine Serif' -or $p[2] -cnotin '14','16') {throw 'Unsupported private font'}
            $font=$fonts[$p[1]+'/'+$p[2]]
            $counts.font++
            continue
        }
        # Field 7 of text is an opaque value. In particular tabs are data, not
        # delimiters there. Numeric fields are strictly decimal, not expressions.
        $last=$p.Length-1
        if ($op -ceq 'text') {$last=6}
        for ($i=1;$i -le $last;$i++) {
            $values[$i]=[int]::Parse($p[$i],[Globalization.NumberStyles]::AllowLeadingSign,[Globalization.CultureInfo]::InvariantCulture)
        }
        $x=$values[1]; $y=$values[2]
        if ($op -ceq 'size') {
            if ($x -le 0 -or $x -gt 8192 -or $y -le 0 -or $y -gt 8192 -or $x*$y -gt 36000000) {throw 'Invalid canvas size'}
            $canvas=[Drawing.Bitmap]::new($x,$y,[Drawing.Imaging.PixelFormat]::Format32bppArgb)
            $g=[Drawing.Graphics]::FromImage($canvas)
            $g.PageUnit=[Drawing.GraphicsUnit]::Pixel
            $g.TextRenderingHint=[Drawing.Text.TextRenderingHint]::AntiAliasGridFit
            $g.Clear([Drawing.Color]::Black)
            continue
        }
        $w=$values[3]; $h=$values[4]
        if ($op -ceq 'clip') {
            if ($w -lt 0 -or $h -lt 0) {throw 'Invalid clip bounds'}
            if (!$w) {$g.ResetClip()} else {$g.SetClip([Drawing.Rectangle]::new($x,$y,$w,$h))}
            $counts.clip++
            continue
        }
        $rgb=$values[$last]
        if ($rgb -lt 0 -or $rgb -gt 16777215) {throw 'Invalid RGB'}
        $brush.Color=[Drawing.Color]::FromArgb(-16777216 -bor $rgb)
        switch -CaseSensitive ($op) {
            'sprite' {
                if (!$ContractFonts -or $rgb -notin 2,3,4 -or $w -lt 1 -or $w -gt 8192 -or $h -lt 1 -or $h -gt 8192) {
                    throw 'Invalid contract sprite'
                }
                $resource=@('assets/sprites.png','assets/sprites-night.png','templates/previews/sprites.png')[$rgb-2]
                $sprite=[Drawing.Bitmap]::new("$PSScriptRoot/../../$resource")
                $state=$g.Save()
                try {
                    $g.InterpolationMode=[Drawing.Drawing2D.InterpolationMode]::NearestNeighbor
                    $g.PixelOffsetMode=[Drawing.Drawing2D.PixelOffsetMode]::Half
                    $g.DrawImage($sprite,[Drawing.Rectangle]::new($x,$y,$w,$h))
                } finally { $g.Restore($state); $sprite.Dispose() }
            }
            'box' {
                if ($w -lt 0 -or $h -lt 0) {throw 'Invalid box dimensions'}
                $g.FillRectangle($brush,$x,$y,$w,$h)
            }
            'tri' {
                $points[0]=[Drawing.Point]::new($x,$y)
                $points[1]=[Drawing.Point]::new($w,$h)
                $points[2]=[Drawing.Point]::new($values[5],$values[6])
                $g.FillPolygon($brush,$points)
            }
            'line' {
                $pen.Color=$brush.Color
                $g.DrawLine($pen,$x,$y,$w,$h)
            }
            'text' {
                $fg=$values[5]
                if ($w -le 0 -or $h -le 0 -or $fg -lt 0 -or $fg -gt 16777215) {throw 'Invalid label'}
                $g.FillRectangle($brush,$x,$y,$w,$h)
                $brush.Color=[Drawing.Color]::FromArgb(-16777216 -bor $fg)
                $face=$font
                if ($ContractFonts -and $p[7] -cmatch '^[\u2700-\u27BF]$') {$face=$fonts["Symbols/$([int]$font.Size)"]}
                $g.DrawString($p[7],$face,$brush,[Drawing.RectangleF]::new($x,$y,$w,$h),$format)
            }
            default {throw 'Unknown drawing primitive'}
        }
        $counts[$op]++
    }
    if (!$canvas -or ($counts.box+$counts.tri+$counts.line+$counts.text) -eq 0) {throw 'No drawing commands'}
    $g.Dispose(); $g=$null
    $stream=[IO.File]::Open($path,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
    try {$canvas.Save($stream,[Drawing.Imaging.ImageFormat]::Png)} finally {$stream.Dispose()}
    [ordered]@{ok=$true;renderer=$(if ($ContractFonts) {'software-contract-system-fonts'} else {'software-replay'});width=$canvas.Width;height=$canvas.Height;commands=$counts;path=$path} | ConvertTo-Json -Compress
} catch {
    throw "UI software replay failed at record ${lineNumber}: $($_.Exception.Message)"
} finally {
    foreach ($resource in $g,$canvas,$brush,$pen,$format) {if ($null -ne $resource) {$resource.Dispose()}}
    foreach ($resource in $fonts.Values) {$resource.Dispose()}
    foreach ($resource in $faces.Values) {$resource.Dispose()}
    $private.Dispose()
}
