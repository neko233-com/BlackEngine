#requires -Version 7.4
# Builds one PNG contact sheet from a visual-verify report (default:
# build/shots/visual-report.txt written by tools/visual-gallery.ps1).
# Windows-only (System.Drawing); purely offline over rendered files.
param(
    [string]$Report = 'build/shots/visual-report.txt',
    [string]$Out = 'build/visual-contact-sheet.png',
    [int]$Columns = 6,
    [int]$CellW = 224,
    [int]$CellH = 150
)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$root = Split-Path -Parent $PSScriptRoot
Push-Location $root
try {
    if (-not (Test-Path -LiteralPath $Report)) { throw "report not found: $Report" }
    $entries = @()
    foreach ($line in Get-Content -LiteralPath $Report) {
        if ($line -match '^(OK|FAIL)\s+(\S+)\s+(\S+)') {
            $entries += [pscustomobject]@{ Ok = ($Matches[1] -eq 'OK'); Name = $Matches[2]; Path = $Matches[3] }
        }
    }
    if ($entries.Count -eq 0) { throw "no entries in $Report" }
    $labelH = 22
    $pad = 8
    $rows = [int][math]::Ceiling($entries.Count / $Columns)
    $sheet = New-Object System.Drawing.Bitmap([int]($Columns * $CellW + $pad * 2), [int]($rows * ($CellH + $labelH) + $pad * 2))
    $g = [System.Drawing.Graphics]::FromImage($sheet)
    $g.Clear([System.Drawing.Color]::FromArgb(14, 16, 22))
    $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::NearestNeighbor
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::Half
    $font = New-Object System.Drawing.Font('Consolas', 8.5)
    $brushOk = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(214, 222, 234))
    $brushBad = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 110, 110))
    $border = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(48, 56, 72))
    $i = 0
    foreach ($e in $entries) {
        $col = [int]($i % $Columns)
        $row = [int][math]::Floor($i / $Columns)
        $cx = [int]($pad + $col * $CellW)
        $cy = [int]($pad + $row * ($CellH + $labelH))
        $box = [System.Drawing.Rectangle]::new(($cx + 4), $cy, ($CellW - 8), ($CellH - 2))
        $g.DrawRectangle($border, $box)
        $path = $e.Path
        if (-not (Test-Path -LiteralPath $path)) { $path = Join-Path $root $e.Path }
        if (Test-Path -LiteralPath $path) {
            $img = [System.Drawing.Image]::FromFile((Resolve-Path -LiteralPath $path).Path)
            try {
                $s = [math]::Min(($box.Width - 8) / $img.Width, ($box.Height - 6) / $img.Height)
                $dw = [int]($img.Width * $s); $dh = [int]($img.Height * $s)
                $dx = $box.X + [int](($box.Width - $dw) / 2); $dy = $box.Y + [int](($box.Height - $dh) / 2)
                $g.DrawImage($img, [int]$dx, [int]$dy, [int]$dw, [int]$dh)
            } finally { $img.Dispose() }
        }
        $label = if ($e.Ok) { $e.Name } else { 'FAIL ' + $e.Name }
        $brush = if ($e.Ok) { $brushOk } else { $brushBad }
        $g.DrawString($label, $font, $brush, [single]($cx + 6), [single]($cy + $CellH + 2))
        $i++
    }
    $g.Dispose()
    [IO.Directory]::CreateDirectory((Split-Path -Parent (Join-Path $root $Out))) | Out-Null
    $target = if ([IO.Path]::IsPathRooted($Out)) { $Out } else { Join-Path $root $Out }
    $sheet.Save($target, [System.Drawing.Imaging.ImageFormat]::Png)
    $sheet.Dispose()
    "contact sheet: $target ($($entries.Count) items, ${Columns}x${rows})"
}
finally { Pop-Location }