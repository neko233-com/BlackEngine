#requires -Version 7.7
# Actual Android bytecode from the supplied APK. The Apple host verifies
# root names and values at the same Embed ABI, separate from device rendering.
param([Parameter(Mandatory)][string]$Apk)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
. "$root/scripts/guard.ps1"
if(!$IsMacOS -or [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'Arm64'){
    throw 'Android archive interop check requires a native Apple Silicon host'
}
$kit=& "$root/tools/apple/build-embed.ps1" -Action Status | ConvertFrom-Json
if(!$kit.installed -or !$kit.macosRuntime.valid){throw "Approved Apple Embed SDK unavailable: $($kit.reason)"}
$run=New-BeRunCache
try {
    $work=$run.FullName
    $zip=[IO.Compression.ZipFile]::OpenRead((Resolve-Path -LiteralPath $Apk).Path)
    try {
        $entry=$zip.GetEntry('assets/modules/gameplay.wanglib')
        if(!$entry -or $entry.Length -lt 8 -or $entry.Length -gt 16MB){throw 'Missing bounded Android gameplay archive'}
        [IO.Compression.ZipFileExtensions]::ExtractToFile($entry,"$work/gameplay.wanglib",$false)
    }finally{$zip.Dispose()}
    $exe=Invoke-BeBuildBin -Wang (Get-Wang) -Root $root -Entry "$PSScriptRoot/tests/EmbedClockProbe.wang" `
        -OutDir "$work/bin" -RequireOwnership -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 150 -SlotWaitSeconds 30
    Push-Location -LiteralPath $work
    try{Invoke-BeProcess $exe.Exe.FullName @($kit.macosRuntime.path,'gameplay.wanglib') 45 -SlotWaitSeconds 30}
    finally{Pop-Location}
}finally{Close-BeRunCache $run}
