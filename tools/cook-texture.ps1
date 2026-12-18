#requires -Version 7.5
# Build tool only: the player reads a bounded raw texture and never embeds Node.
param(
    [string]$Texture = "$PSScriptRoot/../assets/player.texture.json",
    [string]$OutFile = "$PSScriptRoot/../build/player.betex",
    [ref]$Dependencies,
    [string]$Cache = "$PSScriptRoot/../build/texture-cache",
    [switch]$Rebuild
)
$ErrorActionPreference = 'Stop'
$source = Get-Item -LiteralPath $Texture
$dest = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutFile)
if (!$dest.EndsWith('.betex') -or $source.FullName -eq $dest) { throw 'Expected separate .betex output' }
[IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dest)) | Out-Null
$tmp = "$dest.$([guid]::NewGuid()).tmp"
try {
    # The cache is content addressed inside texture-import.mjs: switching export
    # platform or re-running a build reuses unchanged cooked pixels instead of
    # decoding every layer again. Pass -Rebuild to force a fresh import.
    $argv = @($source.FullName, $tmp, '--deps')
    if (!$Rebuild -and $Cache) {
        $argv += @('--cache', $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Cache))
    }
    # Keep importer diagnostics inside the caught error. A separate stderr
    # record can otherwise terminate the preview's Receive-Job on a partial save.
    $paths = & node "$PSScriptRoot/texture-import.mjs" @argv 2>&1
    if ($LASTEXITCODE) { throw "Texture import failed: $($paths -join ' ')" }
    if ($Dependencies) { $Dependencies.Value = @($paths | ConvertFrom-Json) }
    & "$PSScriptRoot/update-player.ps1" -Texture -ValidatePayload ([IO.File]::ReadAllBytes($tmp))
    [IO.File]::Move($tmp, $dest, $true)
    "sha256=$((Get-FileHash -LiteralPath $dest).Hash) texture=$dest"
} finally { [IO.File]::Delete($tmp) }
