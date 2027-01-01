#requires -Version 7.5
# Explicit static-preview experiment; output is not a signed update format.
param([Parameter(Mandatory)][string]$Texture,[Parameter(Mandatory)][string]$OutFile)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/wang.ps1"
. "$PSScriptRoot/texture-source.ps1"
. "$PSScriptRoot/windows/static-two-texture.ps1"
$root=Split-Path -Parent $PSScriptRoot
$source=(Get-BeTextureFile $Texture).FullName
$dest=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutFile)
Assert-BeTextureScope $dest
if ([IO.Path]::GetExtension($dest) -ine '.bts' -or [IO.Path]::Exists($dest)) { throw 'Expected a new .bts output' }
$parent=Get-Item -LiteralPath ([IO.Path]::GetDirectoryName($dest)) -Force
if (!$parent.PSIsContainer -or $parent.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Output parent must be an ordinary directory' }
for($part=$parent;$null -ne $part;$part=$part.Parent) {
    if ($part.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Linked output ancestry is not allowed' }
}
$inputs=[Collections.Generic.Dictionary[string,string]]::new([StringComparer]::Ordinal)
$inputs.Add($source,(Get-BeSha256File $source))
$files=@(Get-BeTextureSources $source $inputs[$source])
if ($files.Count -ne 2) { throw 'Expected exactly two PNG layers' }
foreach($file in $files) {
    if ([IO.Path]::GetExtension($file) -ine '.png') { throw 'Static two-texture preview requires PNG layers' }
    if (!$inputs.ContainsKey($file)) { $inputs.Add($file,(Get-BeSha256File $file)) }
}
$sandbox=$env:WANG_SANDBOX
if ($sandbox) {
    $storage=if (Get-BeInstalledBundle) {Get-BeInstalledData} else {$root}
    Assert-BeTextureScope "$storage/.wang-tmp/be-guard"
}
$run=New-BeRunCache
try {
    $work=$run.FullName
    for($i=0;$i -lt 2;$i++) {
        $file=Get-BeTextureFile $files[$i]
        [IO.File]::Copy($file.FullName,"$work/$i.png",$false)
        if ((Get-BeSha256File "$work/$i.png") -cne $inputs[$file.FullName]) { throw 'PNG changed during staging' }
    }
    $wang=Get-Wang
    Push-Location -LiteralPath $root
    try {
        $app=Invoke-BeBuildBin -Wang $wang -Root $root -Entry 'src/tools/CookStaticTwoPng.wang' -OutDir "$work/bin" -RequireOwnership -TimeoutSeconds 180 -SlotWaitSeconds 30 -ExtraArgs @('--backend','native','--no-plugins')
    } finally { Pop-Location }
    $lines=[Collections.Generic.List[string]]::new()
    Push-Location -LiteralPath $work
    try {
        if($sandbox){$env:WANG_SANDBOX=$work}
        Invoke-BeProcess $app.Exe.FullName @('png','png') 120 -SlotWaitSeconds 30 | ForEach-Object {$lines.Add([string]$_)}
    } finally {
        Pop-Location
        if($sandbox){$env:WANG_SANDBOX=$sandbox}
    }
    if($lines.Count -ne 1 -or $lines[0] -cne 'BTS_OK'){throw 'Unexpected static texture import result'}
    $stage=Get-Item -LiteralPath "$work/output.bts" -Force
    if($stage.PSIsContainer -or $stage.Attributes -band [IO.FileAttributes]::ReparsePoint -or $stage.Length -gt 50331680){throw 'Invalid staged static texture'}
    $bytes=[IO.File]::ReadAllBytes($stage.FullName)
    $null=Get-BeStaticTwoTextureDepth $bytes
    foreach($pair in $inputs.GetEnumerator()) {
        if((Get-BeSha256File $pair.Key) -cne $pair.Value){throw 'Source changed during texture cook'}
    }
    $stream=[IO.File]::Open($dest,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
    try { $stream.Write($bytes,0,$bytes.Length); $stream.Flush($true) } finally { $stream.Dispose() }
    "BTS1=$dest sha256=$([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes)))"
} finally { Close-BeRunCache $run }
