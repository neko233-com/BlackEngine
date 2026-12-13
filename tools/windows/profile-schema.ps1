# BEPF1 binds to the exact staged project sources, not the live layout hash.
param([Parameter(Mandatory)][string]$Source)
$ErrorActionPreference='Stop'
$src=[IO.Path]::GetFullPath($Source)
$files=[string[]]@(Get-ChildItem -LiteralPath $src -Recurse -Force -File -Filter '*.wang' |
    ForEach-Object { [IO.Path]::GetRelativePath($src,$_.FullName) })
if (!$files.Count) { throw 'Missing staged project sources' }
[Array]::Sort($files,[StringComparer]::Ordinal)
$lines=foreach ($name in $files) { $name+':'+(Get-FileHash -LiteralPath "$src/$name").Hash }
[Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($lines -join [char]10)))
