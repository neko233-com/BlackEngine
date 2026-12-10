# Convert a binary-free ASCII PPM (P3) written by the engine into PNG, so frames
# can be eyeballed and diffed. Pure .NET, no external tools.
param(
    [Parameter(Mandatory = $true)][string]$In,
    [string]$Out
)

$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing

$inPath = (Resolve-Path -LiteralPath $In).Path
if (-not $Out) { $Out = [IO.Path]::ChangeExtension($inPath, ".png") }

$text = Get-Content -LiteralPath $inPath -Raw
$tokens = $text -split "\s+" | Where-Object { $_ -ne "" }
if ($tokens[0] -ne "P3") { throw "not a P3 PPM: $inPath" }
$w = [int]$tokens[1]
$h = [int]$tokens[2]
$maxv = [int]$tokens[3]
if ($maxv -ne 255) { throw "only maxval 255 supported, got $maxv" }

$bmp = New-Object System.Drawing.Bitmap $w, $h
$idx = 4
for ($y = 0; $y -lt $h; $y++) {
    for ($x = 0; $x -lt $w; $x++) {
        $r = [int]$tokens[$idx]; $g = [int]$tokens[$idx + 1]; $b = [int]$tokens[$idx + 2]
        $idx += 3
        $bmp.SetPixel($x, $y, [System.Drawing.Color]::FromArgb(255, $r, $g, $b))
    }
}
$bmp.Save($Out, [System.Drawing.Imaging.ImageFormat]::Png)
$bmp.Dispose()
$mb = [math]::Round((Get-Item -LiteralPath $Out).Length / 1MB, 2)
if ($mb -lt 0.01) { $mb = 0.01 }
"ppm2png: $w x $h -> $Out  $mb MB"
