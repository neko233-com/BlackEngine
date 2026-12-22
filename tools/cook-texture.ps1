#requires -Version 7.5
# Offline Wang importer. Only the validated BTX payload ships to players.
param(
    [string]$Texture = "$PSScriptRoot/../assets/player.texture.json",
    [string]$OutFile = "$PSScriptRoot/../build/player.betex",
    [ref]$Dependencies,
    [string]$Cache = "$PSScriptRoot/../build/texture-cache",
    [switch]$Rebuild
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/wang.ps1"
. "$PSScriptRoot/texture-source.ps1"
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
$data=$null
$entry=$null
if ($Cache -and !$Rebuild) {
    # Ordered source digests make moving a pair of asset + .meta a hit.
    # File types matter even when different GUID targets have identical bytes.
    $parts=@(
        Get-BeTextureRecipe
        Get-BeSha256File $PSCommandPath
        $inputs[$source]
        foreach ($file in $files) { [IO.Path]::GetExtension($file).ToLowerInvariant(); $inputs[$file] }
    )
    $key=[Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes(($parts -join ':'))))
    $dir=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Cache)
    $entry=Join-Path $dir "$key.betex"
    Assert-BeTextureScope $entry
    try {
        $blob=[IO.FileInfo]::new($entry)
        $pointer=[IO.FileInfo]::new("$entry.sha256")
        if ($blob.Exists -and $pointer.Exists -and $blob.Length -le 16777228 -and $pointer.Length -eq 64 -and
            !(($blob.Attributes -bor $pointer.Attributes -bor $blob.Directory.Attributes) -band [IO.FileAttributes]::ReparsePoint)) {
            $candidate=[IO.File]::ReadAllBytes($entry)
            if ([Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData($candidate)) -ceq [IO.File]::ReadAllText("$entry.sha256")) {
                & "$PSScriptRoot/update-player.ps1" -Texture -ValidatePayload $candidate
                $data=$candidate
            }
        }
    } catch { Write-Verbose "Discarding unreadable texture cache: $_" }
}
$miss=$null -eq $data
if ($miss) { $data=Invoke-BeTextureCook $files $inputs }
foreach ($kv in $inputs.GetEnumerator()) {
    if ((Get-BeSha256File $kv.Key) -cne $kv.Value) { throw "Source changed while cooking: $($kv.Key)" }
}
Write-BeTextureFile $dest $data
$hash=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($data))
if ($entry -and $miss) {
    try {
        Write-BeTextureFile $entry $data
        Write-BeTextureFile "$entry.sha256" ([Text.Encoding]::ASCII.GetBytes($hash.ToLowerInvariant()))
    } catch { Write-Verbose "Optional texture cache unavailable: $_" }
}
if ($Dependencies) { $Dependencies.Value=@($inputs.Keys | Where-Object { $_ -cne $source }) }
"sha256=$hash texture=$dest"
