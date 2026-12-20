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
. "$PSScriptRoot/../scripts/bmp.ps1"
$root=Split-Path $PSScriptRoot
$lib="$root/packages/shader2d"
$gallery="$lib/examples/gallery"
$diagnose="$lib/examples/diagnose"
$guiRoot=Get-BeGuiRoot $lib
if(!$guiRoot.Equals((Get-BeGuiRoot $gallery),[StringComparison]::OrdinalIgnoreCase)){
    throw 'Shader library and consumer require the same wang-gui pin'
}
$wang=Get-Wang
$watch=[Diagnostics.Stopwatch]::StartNew()

function Test-ShaderPixel([int]$X,[int]$Y,[int]$RGB,[int]$Tolerance=0){
    $actual=Get-BeBmpPixel $probe $X $Y
    foreach($shift in 0,8,16){
        $diff=(($actual -shr $shift) -band 255) - (($RGB -shr $shift) -band 255)
        if([Math]::Abs($diff) -gt $Tolerance){
            throw ('Pixel ({0},{1}) expected {2:X6}, got {3:X6}' -f $X,$Y,$RGB,$actual)
        }
    }
}

Push-Location $lib
try {
    $unitTotal=0
    foreach($mode in 'interpreter','native'){
        $argv=@('test','tests')
        if($mode -eq 'native'){$argv+='--native'}
        $result=Invoke-BeProcess $wang $argv 120 -SlotWaitSeconds 30
        $resultText=@($result) -join "`n"
        if(!($resultText -match '\b(\d+) passed\b')){
            throw "Missing $mode test result: $resultText"
        }
        $unitTotal=[int]$Matches[1]
        if($unitTotal -ne 10){throw "Expected 10 $mode unit tests, got ${unitTotal}: $resultText"}
        if($resultText -match '\b[1-9]\d* (skipped|unsupported|failed)\b'){throw "Incomplete $mode suite: $resultText"}
    }
    # Offline shader2d contract lint runs everywhere, with or without a GPU host.
    Push-Location $diagnose
    try {
        $lint=@(Invoke-BeProcess $wang @('run','src/main.wang','--','lint') 120 -SlotWaitSeconds 30) -join "`n"
        if(!($lint -match 'lint ok=true errors=0 warnings=0')){
            throw "Diagnose lint failed: $lint"
        }
    } finally { Pop-Location }
    $hostPlatform = Get-BeHostPlatform
    if (!(Test-BeWangGuiHostBackend -GuiRoot $guiRoot -Platform $hostPlatform)) {
        if ($RequireGpu) { throw "GPU shader probe unavailable: locked wang-gui has no '$hostPlatform' host backend" }
        [ordered]@{scope='shader2d';platform=$hostPlatform;interpreter=$unitTotal;native=$unitTotal;diagnostics='lint';pixels=0;gpu='unavailable';reason="wang-gui lock has no $hostPlatform host backend";png='';ms=$watch.ElapsedMilliseconds} | ConvertTo-Json -Compress
        return
    }
    $cache=New-BeRunCache
    $out=$cache.FullName
    # AOT diagnostics CLI: offline lint plus live compile/link error probes
    # (valid shader, broken vertex, broken fragment, varying type mismatch).
    Set-Location $diagnose
    $diagOut="$out/diag"
    $diagBuild = Invoke-BeBuildBin -Wang $wang -Entry (Join-Path (Get-Location).Path 'src/main.wang') -OutDir $diagOut `
        -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300 -SlotWaitSeconds 30 -Root (Get-Location).Path
    $diagExe=$diagBuild.Exe.FullName
    $diagLint=@(Invoke-BeProcess $diagExe @('lint') 60 -SlotWaitSeconds 30) -join "`n"
    if(!($diagLint -match 'lint ok=true errors=0 warnings=0')){throw "AOT diagnose lint failed: $diagLint"}
    $diagProbe=@(Invoke-BeProcess $diagExe @('probe') 90 -SlotWaitSeconds 30) -join "`n"
    foreach($needle in 'probe valid ok=true','probe broken-vertex detected=true','probe broken-fragment detected=true','probe varying-mismatch detected=true','probe offline-contract detected=true','probe ok=true'){
        if(!($diagProbe -match [regex]::Escape($needle))){throw "Diagnose probe missing '$needle': $diagProbe"}
    }
    Set-Location $gallery
    $galleryBuild = Invoke-BeBuildBin -Wang $wang -Entry (Join-Path (Get-Location).Path 'src/main.wang') -OutDir $out `
        -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300 -SlotWaitSeconds 30 -Root (Get-Location).Path
    $log=Invoke-BeProcess $galleryBuild.Exe.FullName @("$root/assets/sprites.png","$out/probe.bmp","$out/gallery.bmp","$Outline","$Flash","$Dissolve") 90 -SlotWaitSeconds 30
    $renderer=(@($log) -match '^wang-gui OpenGL: ' -join '') -replace '^wang-gui OpenGL: ',''
    if(!$renderer){throw 'Missing OpenGL renderer identity'}
    $probe=Read-BeBmpInfo "$out/probe.bmp"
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
    $frame=Read-BeBmpInfo "$out/gallery.bmp"
    $x=[Math]::Floor(($frame.Width-662)/2)+96
    $y=[Math]::Floor(($frame.Height-260)/2)+131
    if((Get-BeBmpPixel $frame $x $y) -ne 0x75ffc5){throw 'Missing sprite in gallery'}
    $shots=[IO.Directory]::CreateDirectory("$root/build/shots").FullName
    $framePng="$shots/shader2d.png"
    $probePng="$shots/shader2d-probe.png"
    if (!(Convert-BeBmpToPng "$out/gallery.bmp" $framePng)) { $framePng="$shots/shader2d.bmp"; Copy-Item -LiteralPath "$out/gallery.bmp" -Destination $framePng -Force }
    if (!(Convert-BeBmpToPng "$out/probe.bmp" $probePng)) { $probePng="$shots/shader2d-probe.bmp"; Copy-Item -LiteralPath "$out/probe.bmp" -Destination $probePng -Force }
    [ordered]@{scope='shader2d';interpreter=$unitTotal;native=$unitTotal;diagnostics='lint+probe';pixels=16;renderer=$renderer;png=$framePng;ms=$watch.ElapsedMilliseconds} | ConvertTo-Json -Compress
} finally {
    Pop-Location
    if($cache){Close-BeRunCache $cache}
}
