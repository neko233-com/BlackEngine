#requires -Version 7.5
# Repository policy check plus a native smoke run, not a security sandbox.
param([string]$Gui,[switch]$SourceOnly,
      [string]$Editor="$PSScriptRoot/../editor")
$ErrorActionPreference='Stop'
. "$PSScriptRoot/wang.ps1"
$wang=Get-Wang
. "$PSScriptRoot/resolve-gui.ps1"
. "$PSScriptRoot/../scripts/bmp.ps1"
$editorRoot=(Get-Item -LiteralPath $Editor).FullName
$guiRoot=Get-BeGuiRoot -Editor $editorRoot
if($Gui -and (Get-Item -LiteralPath $Gui).FullName -ne $guiRoot){
    throw 'Expected the Git checkout pinned by the editor lock'
}
# The pinned upstream suite owns backend imports and ABI policy. Let Wang
# resolve the editor's actual imports instead of guessing from DLL names.
$engine=(Get-Item -LiteralPath "$PSScriptRoot/..").FullName
if ($editorRoot -ne (Get-Item -LiteralPath "$engine/editor").FullName) {
    Push-Location -LiteralPath $editorRoot
    try { Invoke-BeProcess $wang @('check','src/main.wang','--ownership') 300 } finally { Pop-Location }
}
Push-Location -LiteralPath $engine
try {
    Invoke-BeProcess $wang @('run','tools/be.wang','--','gui','check') 300
    if ($SourceOnly) { return }
} finally { Pop-Location }
function Run-Wang {
    Invoke-BeProcess $wang $args 900 | ForEach-Object {
        if ($_ -match '\b[1-9]\d* unsupported\b') { throw "Incomplete suite: $_" }
        $_
    }

}
$run=New-BeRunCache
Push-Location -LiteralPath $guiRoot
try {
    Run-Wang check src/gui.wang
    Run-Wang test tests
    $hostPlatform = Get-BeHostPlatform
    if (!(Test-BeWangGuiHostBackend -GuiRoot $guiRoot -Platform $hostPlatform)) {
        throw "wang-gui native backend unavailable for host platform '$hostPlatform'"
    }
    Run-Wang test tests --native
    $out=$run.FullName
    $shots=[IO.Directory]::CreateDirectory("$PSScriptRoot/../build/shots/gui").FullName
    $exe=Get-BeExecutableName 'wang-gui'
    Invoke-BeBuildBin -Wang $wang -Entry 'examples/hello.wang' -OutDir $out -Root $guiRoot -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 900
    Invoke-BeProcess "$out/$exe" @("$out/frame.bmp") 90
    $bmp=Read-BeBmpInfo "$out/frame.bmp"
    $colors=Get-BeBmpSampleColors $bmp 3
    if ($colors -lt 6) { throw 'Unexpectedly blank GPU readback' }
    $framePng="$shots/frame.png"
    if (!(Convert-BeBmpToPng "$out/frame.bmp" $framePng)) { $framePng="$shots/frame.bmp"; Copy-Item -LiteralPath "$out/frame.bmp" -Destination $framePng -Force }
    "GPU evidence: $framePng ($($bmp.Width)x$($bmp.Height), sampled $colors colors)"
    # A near surface must occlude a later far draw, but not the UI overlay.
    Invoke-BeBuildBin -Wang $wang -Entry 'examples/mesh.wang' -OutDir "$out/mesh" -Root $guiRoot -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 900
    Invoke-BeProcess "$out/mesh/$exe" @("$out/mesh.bmp") 90
    $bmp=Read-BeBmpInfo "$out/mesh.bmp"
    $near=Get-BeBmpPixel $bmp 121 121
    $overlay=Get-BeBmpPixel $bmp 99 85
    if ($near -ne 0x50d698 -or $overlay -ne 0x9676ff) {
        throw ('Unexpected depth or overlay: near={0:X6}, UI={1:X6}' -f $near,$overlay)
    }
    $meshPng="$shots/mesh.png"
    if (!(Convert-BeBmpToPng "$out/mesh.bmp" $meshPng)) { $meshPng="$shots/mesh.bmp"; Copy-Item -LiteralPath "$out/mesh.bmp" -Destination $meshPng -Force }
    "GPU depth and UI overlay passed: $meshPng"
    # Directed HWND message probes remain Windows-only harnesses.
    if ($IsWindows) {
        foreach($probe in 'multi_window_hwnd','studio_hwnd'){
            $dir=Join-Path $out $probe
            Invoke-BeBuildBin -Wang $wang -Entry "tests/$Probe.wang" -OutDir $dir -Root $guiRoot -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 900
            Invoke-BeProcess "$dir/$exe" @("$dir/main.bmp","$dir/second.bmp") 90
            foreach($view in 'main','second'){
                $bmp=Read-BeBmpInfo "$dir/$view.bmp"
                $colors=Get-BeBmpSampleColors $bmp 5
                if($colors -lt 4){throw "Blank GPU readback for $probe $view"}
                $target=Join-Path $shots "$probe-$view.png"
                if (!(Convert-BeBmpToPng "$dir/$view.bmp" $target)) { $target=Join-Path $shots "$probe-$view.bmp"; Copy-Item -LiteralPath "$dir/$view.bmp" -Destination $target -Force }
                "GPU evidence: $target ($($bmp.Width)x$($bmp.Height), sampled $colors colors)"
            }
        }
    } else {
        "Windows HWND probes skipped on $hostPlatform"
    }
} finally { Pop-Location; Close-BeRunCache $run }
