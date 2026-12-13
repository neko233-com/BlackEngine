#requires -Version 7.5
param(
    [string]$Audio = "$PSScriptRoot/../assets/player.audio.json",
    [string]$OutFile = "$PSScriptRoot/../build/player.beaudio",
    [ref]$Dependencies
)
$ErrorActionPreference = 'Stop'
$source = Get-Item -LiteralPath $Audio
$dest = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutFile)
if (!$dest.EndsWith('.beaudio') -or $source.FullName -eq $dest) { throw 'Expected separate .beaudio output' }
[IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dest)) | Out-Null
$tmp = "$dest.$([guid]::NewGuid()).tmp"
try {
    $paths = & node "$PSScriptRoot/audio-import.mjs" $source.FullName $tmp
    if ($LASTEXITCODE) { throw 'Audio import failed' }
    if ($Dependencies) { $Dependencies.Value = @($paths | ConvertFrom-Json) }
    & "$PSScriptRoot/update-player.ps1" -Audio -ValidatePayload ([IO.File]::ReadAllBytes($tmp))
    [IO.File]::Move($tmp, $dest, $true)
    "sha256=$((Get-FileHash -LiteralPath $dest).Hash) audio=$dest"
} finally { [IO.File]::Delete($tmp) }
