#requires -Version 7.5
param([Parameter(Mandatory)][string]$Project,
      [ValidateSet('wgl','d3d12')][string]$GraphicsBackend='d3d12')
$ErrorActionPreference='Stop'
. "$PSScriptRoot/preview-backend.ps1"
$id=(& "$PSScriptRoot/../player-identity.ps1" -Project $Project -RequireGraph).applicationId
$dir=Join-Path $Project 'build/player'
$marker="$dir/Game.profiles"
$game="$dir/Game.exe"
foreach ($path in $Project,"$Project/build",$dir,$marker,$game) {
    if (![IO.Path]::Exists($path)) { throw 'Missing player profiles support; rebuild the project' }
    $file=Get-Item -Force -LiteralPath $path
    if ($file.LinkType -or ($file.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw 'Refusing a linked profile build'
    }
}
$stream=[IO.File]::OpenRead($game)
try {
    $expected='BEPROFILES1:'+[Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData($stream))+':'+$id
    if ((Get-Item -LiteralPath $marker).Length -ne $expected.Length -or
        [Text.Encoding]::ASCII.GetString([IO.File]::ReadAllBytes($marker)) -cne $expected) {
        throw 'Player profile proof does not match Game.exe and applicationId; rebuild the project'
    }
    Assert-PreviewBackend -Stream $stream -GraphicsBackend $GraphicsBackend
} finally { $stream.Dispose() }
$id
