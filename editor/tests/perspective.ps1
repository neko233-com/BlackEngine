#requires -Version 7.7
param([string]$Wang=$env:WANG_EXE)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../../tools/resolve-gui.ps1"
$guiRoot=Get-BeGuiRoot
$root=[IO.Path]::GetFullPath("$PSScriptRoot/..")
. "$PSScriptRoot/../tools/resolve-compiler.ps1"
$Wang=Resolve-EditorCompiler $Wang
$out=[IO.Directory]::CreateDirectory("$root/build/perspective-$([guid]::NewGuid().ToString('N'))").FullName
"Perspective probe: $out"
Push-Location $root
try {
    Invoke-BeBuildBin -Wang $Wang -Entry 'tests/Perspective.wang' -OutDir "$out/bin" -Root (Split-Path $PSScriptRoot) -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300
    [void][IO.Directory]::CreateDirectory("$out/bin/fonts")
    foreach ($file in 'NotoSansSC-Regular.ttf','NotoSerifSC-Regular.ttf') {
        Copy-Item -LiteralPath "$guiRoot/fonts/private/$file" -Destination "$out/bin/fonts"
    }
    [void][IO.Directory]::CreateDirectory("$out/assets/models")
    foreach ($file in 'gameplay.scene.json','models/orbit.glb') {
        Copy-Item -LiteralPath "$root/../assets/$file" -Destination "$out/assets/$file"
    }
    & "$out/bin/BlackEngine-Editor.exe" $out | Tee-Object "$out/perspective.log"
    if ($LASTEXITCODE) { throw "Perspective probe failed $LASTEXITCODE" }
    Add-Type -AssemblyName System.Drawing
    foreach ($image in 'wide-guides','wide-grid','wide-natural','wide-tele','wide-classic',
        'empty','far','near','front-first','front-last','behind','inside-near','past-far','wall',
        'offset','offset-moving','offset-cancel','pivot','orbit','ortho','glb','horizon','flight','cancel','ortho-return') {
        $bmp=[Drawing.Bitmap]::new("$out/$image.bmp")
        try { $bmp.Save("$out/$image.png",[Drawing.Imaging.ImageFormat]::Png) }
        finally { $bmp.Dispose() }
    }
    function Hash([string]$Name) { (Get-FileHash "$out/$Name.png").Hash }
    if ((Hash wide-guides) -eq (Hash wide-grid) -or (Hash wide-grid) -eq (Hash wide-natural)) {
        throw 'Slot labels or grid visibility did not affect the wide panel'
    }
    # Read the shaded pass independently from the ID pass. Across the same
    # off-axis marker, the classic lens stretches it most, telephoto least.
    $spans = foreach ($profile in 'classic','natural','tele') {
        $bmp=[Drawing.Bitmap]::new("$out/wide-$profile.png")
        try {
            $width=0
            $background=$bmp.GetPixel(78,113).ToArgb()
            for ($x=77;$x -lt 757;$x++) {
                if ($bmp.GetPixel($x,113).ToArgb() -ne $background) { $width++ }
            }
            $center=@{classic=698;natural=572;tele=564}[$profile]
            if ($bmp.GetPixel($center,113).ToArgb() -eq $background) {throw "Missing wide $profile marker"}
            $width
        } finally { $bmp.Dispose() }
    }
    if ($spans[0] -le $spans[1] -or $spans[1] -le $spans[2] -or $spans[2] -lt 20) {
        throw "Wide marker extent mismatch classic/natural/tele: $spans"
    }
    foreach ($name in 'behind','inside-near','past-far') {
        if ((Hash $name) -ne (Hash empty)) {throw "Expected invisible geometry: $name"}
    }
    foreach ($name in 'front-first','front-last') {
        if ((Hash $name) -ne (Hash near)) {throw "Far cube leaked through: $name"}
    }
    if ((Hash offset) -ne (Hash offset-cancel) -or (Hash offset) -eq (Hash offset-moving) -or
        (Hash pivot) -eq (Hash orbit) -or (Hash ortho) -ne (Hash ortho-return) -or (Hash glb) -ne (Hash cancel) -or
        (Hash glb) -eq (Hash ortho) -or (Hash horizon) -eq (Hash glb) -or (Hash horizon) -eq (Hash flight)) {
        throw 'Projection or flight readback mismatch'
    }
    $empty=[Drawing.Bitmap]::new("$out/empty.png")
    function Measure-Span([string]$Name) {
        $bmp=[Drawing.Bitmap]::new("$out/$Name.png")
        try {
            $width=0
            for ($x=0;$x -lt $bmp.Width;$x++) {
                if ($bmp.GetPixel($x,241).ToArgb() -ne $empty.GetPixel($x,241).ToArgb()) {
                    if ($x -lt 77 -or $x -ge 757) { throw "Horizontal scissor leak $Name" }
                    $width++
                }
            }
            return $width
        } finally { $bmp.Dispose() }
    }
    try {
        $front=Measure-Span near
        $back=Measure-Span far
        $wall=Measure-Span wall
        if ($back -lt 40 -or $front -lt 2*$back -or $wall -ne 680) {throw "Extent mismatch near=$front far=$back wall=$wall"}
        $image=[Drawing.Bitmap]::new("$out/wall.png")
        try {
            for ($y=0;$y -lt $image.Height;$y++) {
                $different=$image.GetPixel(417,$y).ToArgb() -ne $empty.GetPixel(417,$y).ToArgb()
                if ($different -ne ($y -ge 45 -and $y -lt 437)) {throw "Vertical scissor error at y=$y"}
            }
        } finally { $image.Dispose() }
    } finally {$empty.Dispose()}
    # The camera is within 0.02 radians of level. The sky must be empty
    # and the first unobstructed ground strip must show spaced grid lines.
    $image=[Drawing.Bitmap]::new("$out/horizon.png")
    try {
        $sky=$image.GetPixel(417,90).ToArgb()
        $lines=0
        for ($x=90;$x -le 744;$x+=3) {
            for ($y=52;$y -le 225;$y+=3) {
                if ($image.GetPixel($x,$y).ToArgb() -ne $sky) {throw 'Grid escaped into the sky'}
            }
            for ($y=262;$y -le 316;$y++) {
                if ($image.GetPixel($x,$y).ToArgb() -ne $sky) { $lines++ }
            }
        }
        if ($lines -lt 50 -or $lines -gt 6000) {throw "Grid missing or saturated: $lines"}
    } finally { $image.Dispose() }
    Get-ChildItem -LiteralPath $out -Filter '*.png' | Sort-Object Name | ForEach-Object {
        (Get-FileHash -LiteralPath $_.FullName).Hash+'  '+$_.Name
    } | Set-Content "$out/frames.sha256"
    "Perspective WGL readback PASS near=$front far=$back wall=$wall px gridSamples=$lines : $out" | Tee-Object "$out/perspective.log" -Append
} finally { Pop-Location }
