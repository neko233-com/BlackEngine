#requires -Version 7.5
# Compare outputs of the Windows project probes, not captured desktop pixels.
param([Parameter(Mandatory)][string]$Wgl,[Parameter(Mandatory)][string]$D3D12,[switch]$ParticleFrames)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
Add-Type -AssemblyName System.Drawing
function Read-FrameSet($path,$backend) {
    $log=Get-Content -LiteralPath "$path/renderer.txt"
    $markers=@($log -match '^\S+ renderer:')
    if (!$markers.Count -or @($markers -cnotmatch "^$backend renderer: ").Count) { throw "Wrong backend: $path" }
    # Normalize the historical BE2 label and the current BE2/BEM3 label while
    # retaining the exact resource id, byte count and full digest for parity.
    $sceneResources=@($log -match '^BE2(?:/BEM3)? resource=303 bytes=[0-9]+ sha256=[0-9a-fA-F]{64}$' |
        ForEach-Object { $_ -replace '^BE2/BEM3 resource=', 'BE2 resource=' } | Sort-Object -Unique)
    $textureResources=@($log -match '^BE3 embedded sha256=[0-9a-fA-F]{64}$' | Sort-Object -Unique)
    if ($sceneResources.Count -ne 1 -or $textureResources.Count -ne 1) { throw 'Missing or inconsistent BE2 and BE3 resources' }
    $resources=@($sceneResources[0],$textureResources[0])
    $frames=Get-Content -Raw -LiteralPath "$path/frames.json"|ConvertFrom-Json
    $images=@(Get-ChildItem -LiteralPath $path -Filter '*.png' -File | Where-Object BaseName -in $frames.tag | Sort-Object Name)
    [pscustomobject]@{renderer=$markers[0];resources=$resources;frames=$frames;images=$images}
}
function Read-Pixels($file,$size) {
    $bmp=[Drawing.Bitmap]::new($file.FullName)
    try {
        $w=$bmp.Width;$h=$bmp.Height
        if ($w -ne $size.width -or $h -ne $size.height) { throw "Bad size: $file" }
        $lock=$bmp.LockBits([Drawing.Rectangle]::new(0,0,$w,$h),'ReadOnly','Format32bppRgb')
        try {
            if ($lock.Stride -ne 4*$w) { throw 'Unexpected pixel stride' }
            $data=[byte[]]::new($w*$h*4)
            [Runtime.InteropServices.Marshal]::Copy($lock.Scan0,$data,0,$data.Length)
            return ,$data
        } finally { $bmp.UnlockBits($lock) }
    } finally { $bmp.Dispose() }
}
$ref=Read-FrameSet $Wgl WGL
$gpu=Read-FrameSet $D3D12 D3D12
if ($ParticleFrames) {
    # test-player-particles.ps1 fixes the viewport and saves four specific
    # readbacks. Do not infer dimensions or coverage from the images under test.
    $size=@{width=960;height=540}
    $leftFx=Get-Content -Raw -LiteralPath "$Wgl/particles.json"|ConvertFrom-Json
    $rightFx=Get-Content -Raw -LiteralPath "$D3D12/particles.json"|ConvertFrom-Json
    if (!$leftFx.enabled -or ($leftFx|ConvertTo-Json -Compress) -cne ($rightFx|ConvertTo-Json -Compress)) {
        throw 'Expected matching enabled particle configurations'
    }
    foreach ($run in $ref,$gpu) {
        if ($run.frames.Count -ne 22 -or ($run.images.Name -join ',') -cne 'initial.png,tick32.png,tick56.png,tick8.png') {
            throw 'Incomplete particle readbacks'
        }
    }
} else {
    $size=Get-Content -Raw -LiteralPath "$Wgl/game.json"|ConvertFrom-Json
}
if (Compare-Object $ref.resources $gpu.resources) { throw 'BE2 scene or BE3 texture mismatch' }
if ($ref.frames.Count -lt 2 -or $ref.frames.Count -ne $gpu.frames.Count) { throw 'Different trace lengths' }
for ($i=0;$i -lt $ref.frames.Count;$i++) {
    $left=$ref.frames[$i];$right=$gpu.frames[$i]
    if (!$left.state -or !$right.state -or $left.tag -cne $right.tag -or
        ($left.state|ConvertTo-Json -Compress) -cne ($right.state|ConvertTo-Json -Compress)) {
        throw "Simulation diverged at $i ($($left.tag))"
    }
    if ($ParticleFrames -and (!$left.vfx -or !$right.vfx -or $left.vfx.tick -ne $right.vfx.tick -or
        $left.vfx.active -ne $right.vfx.active -or $left.vfx.hash -cne $right.vfx.hash)) {
        throw "Particle simulation diverged at $i ($($left.tag))"
    }
}
if ($ref.images.Count -lt 2 -or $ref.images.Count -ne $gpu.images.Count) { throw 'Missing frame images' }
$errors=0
$result=for ($index=0;$index -lt $ref.images.Count;$index++) {
    $file=$ref.images[$index]
    $other=$gpu.images[$index]
    if ($file.Name -cne $other.Name) { throw 'Mismatched frame labels' }
    # Compare decoded RGB when PNG encoders differ. Alpha is not displayed by
    # this swap chain (WGL and DXGI can return different alpha bytes).
    if ((Get-FileHash -LiteralPath $file.FullName).Hash -ceq (Get-FileHash -LiteralPath $other.FullName).Hash) {
        $null=Read-Pixels $file $size
        [ordered]@{name=$file.Name;meanAbsRGB=0;maxChannel=0;pixelsOver4=0;pixels=$size.width*$size.height}
        continue
    }
    [byte[]]$a=Read-Pixels $file $size
    [byte[]]$b=Read-Pixels $other $size
    [long]$sum=0
    $outliers=0
    $peak=0
    for ($i=0;$i -lt $a.Length;$i+=4) {
        $blue=[Math]::Abs([int]$a[$i]-$b[$i])
        $green=[Math]::Abs([int]$a[$i+1]-$b[$i+1])
        $red=[Math]::Abs([int]$a[$i+2]-$b[$i+2])
        $sum+=$blue+$green+$red
        $delta=[Math]::Max($red,[Math]::Max($blue,$green))
        if ($delta -gt 4) { ++$outliers }
        if ($delta -gt $peak) { $peak=$delta }
    }
    $pixels=$a.Length/4
    $mean=$sum/($pixels*3)
    # Allow small shader rounding and rare triangle edges, not a color shift.
    if ($mean -gt 0.5 -or $outliers/$pixels -gt 0.001) { ++$errors }
    [ordered]@{name=$file.Name;meanAbsRGB=$mean;maxChannel=$peak;pixelsOver4=$outliers;pixels=$pixels}
}
[ordered]@{format='be.windows-render-parity/1';wgl=$ref.renderer;d3d12=$gpu.renderer;
    states=$ref.frames.Count;images=$result;failed=$errors}|ConvertTo-Json -Depth 4
if ($errors) { throw "$errors frames outside RGB tolerance" }
