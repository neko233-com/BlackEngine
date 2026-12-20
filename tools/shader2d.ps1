#requires -Version 7.5
# Unified shader2d entry: routes by host platform and locked wang-gui backend.
#   verify  full suite (10 VM + 10 native unit tests, AOT diagnose lint/probe, 16 pixels)
#   lint    offline shader2d contract lint of the built-in GLSL (no GPU/window)
#   sources print built-in vertex/fragment GLSL and uniform contract (no GPU/window)
#   probe   live GL compile/link diagnostics (valid + broken vertex/fragment/varying)
param(
    [ValidateSet('verify','lint','sources','probe')][string]$Action='verify',
    [switch]$RequireGpu,
    [switch]$Json
)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/wang.ps1"
. "$PSScriptRoot/resolve-gui.ps1"
$root=Split-Path $PSScriptRoot
$lib="$root/packages/shader2d"
$diagnose="$lib/examples/diagnose"
$wang=Get-Wang
$hostPlatform=Get-BeHostPlatform

function Get-ShaderGuiRoot {
    $guiRoot=Get-BeGuiRoot $lib
    if(!$guiRoot.Equals((Get-BeGuiRoot $diagnose),[StringComparison]::OrdinalIgnoreCase)){
        throw 'Shader library and diagnose consumer require the same wang-gui pin'
    }
    return $guiRoot
}

if($Action -eq 'verify'){
    $forward=@()
    if($RequireGpu){$forward+='-RequireGpu'}
    & "$PSScriptRoot/test-shader2d.ps1" @forward
    return
}

Push-Location $diagnose
try {
    if($Action -eq 'sources'){
        $out=@(Invoke-BeProcess $wang @('run','src/main.wang','--','sources') 120 -SlotWaitSeconds 30) -join "`n"
        if(!($out -match '# vertex') -or !($out -match '# fragment')){throw "Diagnose sources failed: $out"}
        if($Json){[ordered]@{scope='shader2d';action='sources';platform=$hostPlatform;ok=$true} | ConvertTo-Json -Compress}
        else{Write-Output $out}
        return
    }
    if($Action -eq 'lint'){
        # Offline contract lint: no GPU, window or wang-gui host backend required.
        $out=@(Invoke-BeProcess $wang @('run','src/main.wang','--','lint') 120 -SlotWaitSeconds 30) -join "`n"
        if(!($out -match 'lint ok=true errors=0 warnings=0')){throw "Diagnose lint failed: $out"}
        if($Json){[ordered]@{scope='shader2d';action='lint';platform=$hostPlatform;ok=$true} | ConvertTo-Json -Compress}
        else{Write-Output $out}
        return
    }
    # probe: compile/link against the live window context of the locked host backend.
    $guiRoot=Get-ShaderGuiRoot
    if(!(Test-BeWangGuiHostBackend -GuiRoot $guiRoot -Platform $hostPlatform)){
        if($RequireGpu){throw "GPU shader probe unavailable: locked wang-gui has no '$hostPlatform' host backend"}
        [ordered]@{scope='shader2d';action='probe';platform=$hostPlatform;ok=$false;gpu='unavailable';reason="wang-gui lock has no $hostPlatform host backend"} | ConvertTo-Json -Compress
        return
    }
    $cache=New-BeRunCache
    try {
        $out=$cache.FullName
        $bin="$out/diagnose"
        $null=Invoke-BeBuildBin -Wang $wang -Entry 'src/main.wang' -OutDir $bin -Root $diagnose -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300
        $exe="$bin/$(Get-BeExecutableName 'Shader2dDiagnose')"
        if(!(Test-Path -LiteralPath $exe)){throw "Missing diagnose binary: $exe"}
        $probe=@(Invoke-BeProcess $exe @('probe') 90 -SlotWaitSeconds 30) -join "`n"
        foreach($needle in 'probe valid ok=true','probe broken-vertex detected=true','probe broken-fragment detected=true','probe varying-mismatch detected=true','probe offline-contract detected=true','probe ok=true'){
            if(!($probe -match [regex]::Escape($needle))){throw "Diagnose probe missing '$needle': $probe"}
        }
        if($Json){[ordered]@{scope='shader2d';action='probe';platform=$hostPlatform;ok=$true;gpu='ok'} | ConvertTo-Json -Compress}
        else{Write-Output $probe}
    } finally {
        if($cache){Close-BeRunCache $cache}
    }
} finally {
    Pop-Location
}