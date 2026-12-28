#requires -Version 7.5
param([switch]$Gpu)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/wang.ps1"
. "$PSScriptRoot/../scripts/bmp.ps1"
$wang = Get-Wang
$root = Split-Path $PSScriptRoot

# wang-gui's capture is an uncompressed, bottom-up 32-bit BMP. Hash every
# pixel outside the central scissor against the frame with no live particles.
function Inspect-Frame([string]$Name) {
    $path = Join-Path $out "$Name.bmp"
    $bytes = [IO.File]::ReadAllBytes($path)
    $w = [BitConverter]::ToInt32($bytes,18)
    $h = [BitConverter]::ToInt32($bytes,22)
    if ($w -lt 100 -or $h -lt 100 -or $bytes.Length -ne (54 + 4*$w*$h) -or
        [BitConverter]::ToInt32($bytes,10) -ne 54 -or [BitConverter]::ToInt16($bytes,28) -ne 32) {
        throw "Unexpected WGL readback: $path"
    }
    $dx = [int][Math]::Floor($w/10)
    $dy = [int][Math]::Floor($h/10)
    $border = [Security.Cryptography.IncrementalHash]::CreateHash('SHA256')
    try {
        for ($y=0; $y -lt $h; $y++) {
            $offset = 54 + 4*$w*$y
            if ($y -lt $dy -or $y -ge $h-$dy) {
                $border.AppendData($bytes,$offset,4*$w)
            } else {
                $border.AppendData($bytes,$offset,4*$dx)
                $border.AppendData($bytes,$offset+4*($w-$dx),4*$dx)
            }
        }
        $margin = [Convert]::ToHexString($border.GetHashAndReset())
    } finally { $border.Dispose() }
    $bmp = Read-BeBmpInfo $path
    $changed = 0
    $base = Get-BeBmpPixel $bmp 0 0
    if ($base -ne 0x0b1226) { throw "$Name background mismatch" }
    for ($y=0; $y -lt $h; $y+=4) {
        for ($x=0; $x -lt $w; $x+=4) {
            if ((Get-BeBmpPixel $bmp $x $y) -ne $base) { $changed++ }
        }
    }
    $png=Join-Path $out "$Name.png"
    if (!(Convert-BeBmpToPng $path $png)) { $png=Join-Path $out "$Name.bmp" }
    [pscustomobject]@{ name=$Name; width=$w; height=$h; changedEvery4px=$changed; border=$margin; sha256=(Get-FileHash $path).Hash }
}

Push-Location $root
try {
    foreach ($suite in 'tests/Vfx.test.wang','tests/vfx-render/Render.test.wang') {
        try { Invoke-BeProcess $wang @('test',$suite,'-j','1') 600 }
        catch { throw "$suite interpreter failed: $_" }
        try { Invoke-BeProcess $wang @('test',$suite,'-j','1','--native') 600 }
        catch { throw "$suite native failed: $_" }
    }
    if (!$Gpu) { return }
    $hostPlatform=Get-BeHostPlatform
    . "$root/tools/resolve-gui.ps1"
    $guiRoot=Get-BeGuiRoot -Editor "$root/tests/vfx-render/demo"
    if (!$guiRoot -or !(Test-BeWangGuiHostBackend -GuiRoot $guiRoot -Platform $hostPlatform)) { throw "-Gpu needs a wang-gui host backend on $hostPlatform" }
    $out = [IO.Directory]::CreateDirectory("$root/build/vfx-render/$([guid]::NewGuid().ToString('N'))").FullName
    Set-Location tests/vfx-render/demo
    try {
        $build = Invoke-BeBuildBin -Wang $wang -Entry (Join-Path (Get-Location).Path 'src/main.wang') -OutDir $out `
            -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 600 -Root (Get-Location).Path
    } catch { throw "VfxDemo native build failed: $_" }
    Set-Location $out
    $old = $env:BE_VFX_PROBE
    try {
        $env:BE_VFX_PROBE = '1'
        try { Invoke-BeProcess $build.Exe.FullName @() 120 | Tee-Object "$out/draw.log" }
        catch { throw "VfxDemo probe failed: $_" }
    } finally { $env:BE_VFX_PROBE = $old }
    $frames = [ordered]@{}
    foreach ($name in 'empty','world','canvas','additive','later','world-replay','canvas-replay') {
        $f = Inspect-Frame $name
        if ($name -eq 'empty') {
            if ($f.changedEvery4px -ne 0) { throw 'Expired particles still visible' }
        } elseif ($f.changedEvery4px -lt 100 -or $f.border -ne $frames.empty.border) {
            throw "$name missing particles or scissor leak"
        }
        $frames[$name] = $f
    }
    if ($frames.world.sha256 -ne $frames['world-replay'].sha256 -or
        $frames.canvas.sha256 -ne $frames['canvas-replay'].sha256 -or
        ($frames.Values.sha256 | Sort-Object -Unique).Count -ne 5) { throw 'Replay or spatial/blend/time comparison failed' }
    $frames | ConvertTo-Json | Set-Content "$out/result.json"
    Write-Host "VFX rendering passed: $out"
} finally { Pop-Location }
