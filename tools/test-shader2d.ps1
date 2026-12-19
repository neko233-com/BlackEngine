#requires -Version 7.5
param(
    [ValidateRange(0,4)][int]$Outline=1,
    [ValidateRange(0,255)][int]$Flash=190,
    [ValidateRange(0,255)][int]$Dissolve=103,
    [switch]$RequireGpu
)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/wang.ps1"
. "$PSScriptRoot/resolve-gui.ps1"
$root=Split-Path $PSScriptRoot
$lib="$root/packages/shader2d"
$gallery="$lib/examples/gallery"
$guiRoot=Get-BeGuiRoot $lib
if(!$guiRoot.Equals((Get-BeGuiRoot $gallery),[StringComparison]::OrdinalIgnoreCase)){
    throw 'Shader library and consumer require the same wang-gui pin'
}
$wang=Get-Wang
$watch=[Diagnostics.Stopwatch]::StartNew()

function Test-ShaderPixel([int]$X,[int]$Y,[int]$RGB,[int]$Tolerance=0){
    $actual=$probe.GetPixel($X,$Y).ToArgb() -band 0xffffff
    foreach($shift in 0,8,16){
        $diff=(($actual -shr $shift) -band 255) - (($RGB -shr $shift) -band 255)
        if([Math]::Abs($diff) -gt $Tolerance){
            throw ('Pixel ({0},{1}) expected {2:X6}, got {3:X6}' -f $X,$Y,$RGB,$actual)
        }
    }
}

Push-Location $lib
try {
    foreach($mode in 'interpreter','native'){
        $argv=@('test','tests/Options.test.wang')
        if($mode -eq 'native'){$argv+='--native'}
        $result=Invoke-BeProcess $wang $argv 120 -SlotWaitSeconds 30
        if(!($result -match '\b2 passed\b')){
            throw "Missing $mode test result: $result"
        }
        if($result -match '\b[1-9]\d* (skipped|unsupported|failed)\b'){throw "Incomplete $mode suite: $result"}
    }
    $hostPlatform = if ($IsWindows) { 'windows' } elseif ($IsMacOS) { 'macos' } else { 'linux' }
    $hostBackend = Join-Path $guiRoot "src/$hostPlatform.wang"
    if (!(Test-Path -LiteralPath $hostBackend -PathType Leaf)) {
        if ($RequireGpu) { throw "GPU shader probe unavailable: locked wang-gui has no '$hostPlatform' host backend" }
        [ordered]@{scope='shader2d';platform=$hostPlatform;interpreter=2;native=2;pixels=0;gpu='unavailable';reason="wang-gui lock has no $hostPlatform host backend";png='';ms=$watch.ElapsedMilliseconds} | ConvertTo-Json -Compress
        return
    }
    Set-Location $gallery
    $cache=New-BeRunCache
    $out=$cache.FullName
    $null=Invoke-BeProcess $wang @('build-bin','src/main.wang','--backend','native','--no-plugins','-o',$out) 300 -SlotWaitSeconds 30
    $log=Invoke-BeProcess "$out/$(Get-BeExecutableName 'ShaderGallery')" @("$root/assets/sprites.png","$out/probe.bmp","$out/gallery.bmp","$Outline","$Flash","$Dissolve") 90 -SlotWaitSeconds 30
    $renderer=(@($log) -match '^wang-gui OpenGL: ' -join '') -replace '^wang-gui OpenGL: ',''
    if(!$renderer){throw 'Missing WGL renderer identity'}
    Add-Type -AssemblyName System.Drawing
    $probe=[Drawing.Bitmap]::new("$out/probe.bmp")
    try {
        Test-ShaderPixel 16 16 0xfa9154   # tint
        Test-ShaderPixel 32 16 0x101725   # opaque adjacent tile must not bleed
        Test-ShaderPixel 48 4 0x42e8ff    # outline
        Test-ShaderPixel 48 16 0x75ffc5   # center
        Test-ShaderPixel 80 16 0xffffff   # hit
        Test-ShaderPixel 80 0 0x101725    # transparent outside hit
        Test-ShaderPixel 96 0 0x101725    # dissolved
        Test-ShaderPixel 98 0 0xffb442    # lit edge
        Test-ShaderPixel 99 0 0xffffff    # surviving color
        Test-ShaderPixel 144 16 0x880b12 1 # 128/255 source alpha
        Test-ShaderPixel 160 16 0xffffff  # translated and clipped
        Test-ShaderPixel 162 16 0x101725
        Test-ShaderPixel 208 16 0x101725  # fully gone
        Test-ShaderPixel 240 16 0xf44299  # later UI
        Test-ShaderPixel 272 16 0x75ffc5  # later plain texture
        Test-ShaderPixel 304 16 0x800000 1 # combined tint and flash
    } finally { $probe.Dispose() }
    $frame=[Drawing.Bitmap]::new("$out/gallery.bmp")
    try {
        $x=[Math]::Floor(($frame.Width-662)/2)+96
        $y=[Math]::Floor(($frame.Height-260)/2)+131
        if(($frame.GetPixel($x,$y).ToArgb() -band 0xffffff) -ne 0x75ffc5){throw 'Missing sprite in gallery'}
        $shots=[IO.Directory]::CreateDirectory("$root/build/shots").FullName
        $frame.Save("$shots/shader2d.png",[Drawing.Imaging.ImageFormat]::Png)
        $probeFile=[Drawing.Bitmap]::new("$out/probe.bmp")
        try { $probeFile.Save("$shots/shader2d-probe.png",[Drawing.Imaging.ImageFormat]::Png) }
        finally { $probeFile.Dispose() }
        [ordered]@{scope='shader2d';interpreter=2;native=2;pixels=16;renderer=$renderer;png="$shots/shader2d.png";ms=$watch.ElapsedMilliseconds} | ConvertTo-Json -Compress
    } finally { $frame.Dispose() }
} finally {
    Pop-Location
    if($cache){Close-BeRunCache $cache}
}
