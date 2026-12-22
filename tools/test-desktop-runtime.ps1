#requires -Version 7.7
[CmdletBinding()]
param([switch]$Context)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/wang.ps1"
$tool=Join-Path $PSScriptRoot 'desktop-runtime.ps1'
$source=& $tool | ConvertFrom-Json -DateKind String
if ($source.format -cne 'be.desktop-runtime/1' -or $source.origin -cne 'Source' -or !$source.probe -or
    $source.context -cne 'untested' -or $source.readback -cne 'untested' -or
    $source.sha256 -ne (Get-FileHash -LiteralPath $source.probe).Hash) { throw "Invalid source preflight: $source" }
$run=New-BeRunCache
$oldWang=$env:WANG_EXE
$oldHome=$env:WANG_HOME
try {
    $root=Split-Path $PSScriptRoot
    $probe=Invoke-BeBuildBin -Wang (Get-Wang) -Root $root -Entry 'tests/DesktopDependencyProbe.wang' -OutDir "$($run.FullName)/bin" -RequireOwnership -SlotWaitSeconds 30 -TimeoutSeconds 180 -ExtraArgs @('--backend','native','--no-plugins')
    $evidence=Invoke-BeProcess $probe.Exe.FullName @() 30 -SlotWaitSeconds 30
    if ("$evidence".Trim() -cne 'missing-library=reported missing-export=reported subsequent-lookup=ok') {throw "Incomplete optional dependency diagnostics: $evidence"}
    $name=if($IsWindows){'DesktopRuntimeProbe.exe'}else{'DesktopRuntimeProbe'}
    $exe=Join-Path $run.FullName $name
    Copy-Item -LiteralPath $source.probe -Destination $exe
    $env:WANG_HOME=Join-Path $run.FullName 'no-packages'
    $env:WANG_EXE=Join-Path $run.FullName 'no-compiler'
    Push-Location -LiteralPath $run.FullName
    try {
        $failed=& $tool -Probe $exe -Sha256 ('0'*64) | ConvertFrom-Json
        if ($failed.ok -or $failed.code -cne 'binary') {throw 'Accepted incorrect probe hash'}
        $copy=& $tool -Probe $exe -Sha256 $source.sha256 | ConvertFrom-Json
        if ($copy.origin -cne 'Installed' -or $copy.ok -ne $source.ok -or $copy.code -cne $source.code -or
            $copy.backend -cne $source.backend -or $copy.context -cne 'untested' -or $copy.readback -cne 'untested' -or
            $copy.guiResolver -ne $source.guiResolver -or (Test-Path -LiteralPath $env:WANG_HOME)) {
            throw "Unexpected prebuilt preflight: $copy"
        }
        if ($Context -and $source.ok) {
            $copy=& $tool -Probe $exe -Sha256 $source.sha256 -Context | ConvertFrom-Json
            if ($IsMacOS) {
                if (!$copy.ok -or !$copy.renderer -or !$copy.version -or $copy.context -cne 'current' -or
                    $copy.readback -cne 'rgba8') { throw "Failed CGL round trip: $copy" }
            } elseif ($copy.ok -or $copy.code -cne 'unavailable') {
                throw 'Unexpected standalone context on unsupported platform'
            }
        }
        [ordered]@{ok=$copy.ok;code=$copy.code;backend=$copy.backend;gui=$source.gui;isolated=$true;shaRejected=$true
            missingDependencies=$true;session=$copy.session;context=$copy.context;readback=$copy.readback;renderer=$copy.renderer;version=$copy.version} | ConvertTo-Json -Compress
    } finally { Pop-Location }
} finally {
    $env:WANG_HOME=$oldHome
    $env:WANG_EXE=$oldWang
    Close-BeRunCache $run
}
