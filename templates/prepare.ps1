#requires -Version 7.5
# Demo2D now writes RGB8 and uppercase PNG chunks in the reviewed source.
# Keep the staging guard without rewriting the verified encoder.
param([Parameter(Mandatory)][string]$Stage,[Parameter(Mandatory)][string]$Id)
$ErrorActionPreference = 'Stop'
if ([IO.Path]::GetFileName($Stage) -cnotmatch '^\.be-create-[a-f0-9]{32}$') { throw 'Expected a new template staging directory' }
if ($Id -ne 'demo2d') { return }
$file = Join-Path $Stage 'src/Anime.wang'
$text = [IO.File]::ReadAllText($file).Replace("`r`n","`n")
$hash = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($text)))
if ($hash -ne 'D75C88197BE2DD80CF21E9104328D3C49B90548DFC8A97DC8E66662A08286E92') {
    throw 'Review the Demo2D PNG encoder before updating the template revision'
}
