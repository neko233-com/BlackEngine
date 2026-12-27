#requires -Version 7.5
# Offline Wang importer. Only the validated texture payload ships to players.
param(
    [string]$Texture = "$PSScriptRoot/../assets/player.texture.json",
    [string]$OutFile = "$PSScriptRoot/../build/player.betex",
    [ref]$Dependencies,
    [ref]$SourceHashes,
    [string]$Cache = "$PSScriptRoot/../build/texture-cache",
    [string]$Platform="", [switch]$PassThru, [switch]$CacheOnly,
    [switch]$Rebuild
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/wang.ps1"
. "$PSScriptRoot/texture-source.ps1"
. "$PSScriptRoot/texture-platform.ps1"
$source=(Get-BeTextureFile $Texture).FullName
$dest=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutFile)
if (!$dest.EndsWith('.betex') -or $source -eq $dest) { throw 'Expected separate .betex output' }
Assert-BeTextureScope $dest
$inputs=[Collections.Generic.Dictionary[string,string]]::new([StringComparer]::Ordinal)
$inputs.Add($source,(Get-BeSha256File $source))
$files=@(Get-BeTextureSources $source $inputs[$source])
foreach ($file in $files) {
    if (!$inputs.ContainsKey($file)) { $inputs.Add($file,(Get-BeSha256File $file)) }
}
$Platform=$Platform.ToLowerInvariant()
$format=Get-BeTexturePolicy $Platform @($inputs.Keys)
$dir=''
$entry=''
$stats=@{encoded=0;decoded=0}
if ($Cache) {
    $dir=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Cache)
    Assert-BeTextureScope $dir
    $parts=@(
        Get-BeTextureRecipe
        Get-BeSha256File $PSCommandPath
        Get-BeSha256File "$PSScriptRoot/texture-platform.ps1"
        if ($format -ne 'rgba8') {Get-BeBlockRecipe $format}
        $format
        foreach ($file in $files) { [IO.Path]::GetExtension($file).ToLowerInvariant(); $inputs[$file] }
    )
    $key=Get-BeLayerKey ($parts -join ':')
    if ($Platform) { $entry=Get-BeLayerPath $dir $format "array-$key" }
    else {$entry=Join-Path $dir "$key.betex"}
} elseif ($CacheOnly) {throw 'CacheOnly requires a cache directory'}
$data=Read-BeLayerCache $entry 16777228
if ($data) {
    try {
        & "$PSScriptRoot/update-player.ps1" -Texture -EmbeddedPlatform $Platform -ValidatePayload $data
        $magic=[Text.Encoding]::ASCII.GetString($data,0,4)
        if (($format -eq 'astc' -and $magic -cne 'BTA4') -or ($format -eq 'bc7' -and $magic -cne 'BTB7') -or
            ($format -eq 'rgba8' -and $magic -cnotin 'BTX1','BTX2')) {$data=$null}
    } catch { $data=$null }
}
$miss=$null -eq $data
if ($miss) {
    $raw=Get-BeRawLayers $files $inputs $dir $stats
    $data=Get-BeEncodedLayers $raw $format $dir $stats
    & "$PSScriptRoot/update-player.ps1" -Texture -EmbeddedPlatform $Platform -ValidatePayload $data
}
foreach ($kv in $inputs.GetEnumerator()) {
    if ((Get-BeSha256File $kv.Key) -cne $kv.Value) { throw "Source changed while cooking: $($kv.Key)" }
}
if ((Get-BeTexturePolicy $Platform @($inputs.Keys)) -cne $format) {throw 'Texture settings changed during cook'}
$hash=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($data))
$changed=$false
if ($miss -and $entry) {Save-BeLayerCache $entry $data ([ref]$changed)}
if ($CacheOnly) { $dest=$entry }
else { Write-BeTextureFile $dest $data ([ref]$changed) }
if ($SourceHashes) { $SourceHashes.Value=$inputs }
if ($Dependencies) { $Dependencies.Value=@($inputs.Keys | Where-Object { $_ -cne $source }) }
if ($PassThru) {
    [pscustomobject]@{path=$dest;sha256=$hash;platform=$Platform;format=$format;cacheHit=!$miss
        decoded=$stats.decoded;encoded=$stats.encoded;written=$changed;bytes=$data.Length}
} else { "sha256=$hash texture=$dest" }
