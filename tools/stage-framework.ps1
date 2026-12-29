#requires -Version 7.5
# Mirror the explicit, project-owned fw dependency installed by framework.ps1.
# Only for fresh, trusted player stages. Never run package hooks or a resolver.
param([Parameter(Mandatory)][string]$Project,
      [Parameter(Mandatory,ParameterSetName='Copy')][string]$Stage,
      [Parameter(Mandatory,ParameterSetName='Read')][switch]$Snapshot)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$utf=[Text.UTF8Encoding]::new($false,$true)
$vendor='vendor/Framework233-BlackEngine'

function Check-Local([string]$Path) {
    for ($p=$Path; $p; $p=[IO.Path]::GetDirectoryName($p)) {
        # macOS system aliases (/var -> /private/var, /tmp, /etc) are normal
        # OS symlinks, not project-controlled reparse points.
        if (!$IsWindows -and $p -in @('/var','/tmp','/etc')) { continue }
        if ([IO.File]::GetAttributes($p) -band [IO.FileAttributes]::ReparsePoint) {
            throw "Linked framework path: $p"
        }
    }
}
function Read-Local([string]$Path,[int]$Limit) {
    Check-Local $Path
    $item=Get-Item -LiteralPath $Path -Force
    if ($item.PSIsContainer -or $item.LinkType -or $item.Length -gt $Limit) {
        throw "Invalid, linked or oversized framework file: $Path"
    }
    $stream=[IO.File]::OpenRead($Path)
    try {
        if ($stream.Length -gt $Limit) {throw "Oversized framework file: $Path"}
        $bytes=[byte[]]::new($stream.Length)
        $stream.ReadExactly($bytes,0,$bytes.Length)
        if ($stream.ReadByte() -ne -1) {throw "Framework source changed: $Path"}
        return ,$bytes
    } finally { $stream.Dispose() }
}
function Uses-Framework([string]$Manifest) {
    if (![IO.Path]::Exists($Manifest)) {return $false}
    $text=$utf.GetString((Read-Local $Manifest 4MB)).TrimStart([char]0xfeff)
    # Match the installer's simple, one-line declaration subset. No TOML
    # evaluation, path expansion, git access or forwarding of other tables.
    if ($text -notmatch '(?im)^[ \t]*(?:["'']?fw["'']?\s*[.=]|\[?["'']?dependencies["'']?\s*[.=].*\bfw\b)') {return $false}
    if ($text -match '"""|''{3}|\r(?!\n)|\x00') {throw 'Ambiguous framework manifest'}
    $table=''
    $declared=$false
    $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($line in $text.Split([char]10)) {
        if ($line -match '^\s*(?:#.*)?$') {continue}
        if ($line -cmatch '^\s*\[([a-zA-Z0-9_.-]+)\]\s*(?:#.*)?$') {
            $table=$Matches[1]
            if (!$seen.Add($table) -or $table -like 'dependencies.*') {throw 'Ambiguous framework table'}
            continue
        }
        if ($line -cnotmatch '^\s*([a-zA-Z0-9_-]+)\s*=') {throw 'Unsupported framework declaration syntax'}
        $key=$Matches[1]
        if ($key -eq 'dependencies') {throw 'Inline dependencies are unsupported'}
        if ($table -ne 'dependencies' -or $key -ne 'fw') {continue}
        if ($declared -or $table -cne 'dependencies' -or
            $line -cnotmatch '^\s*fw\s*=\s*\{\s*path\s*=\s*"vendor/Framework233-BlackEngine"\s*,?\s*\}\s*(?:#.*)?$') {
            throw 'Expected one explicit fw dependency on vendor/Framework233-BlackEngine'
        }
        $declared=$true
    }
    if ($declared -and !$seen.Contains('package')) {throw 'Missing project package table'}
    return $declared
}

$Project=(Get-Item -LiteralPath $Project -Force).FullName
if (!(Uses-Framework "$Project/wang.toml")) {return}
$source="$Project/$vendor"
$package=$utf.GetString((Read-Local "$source/wang.toml" 4MB))
if ($package -cnotmatch '\A(?:\uFEFF)?\s*\[package\]\s+name\s*=\s*"Framework233-BlackEngine"\s+version\s*=\s*"([0-9]+\.[0-9]+\.[0-9]+)"\s+entry\s*=\s*"src/Lib\.wang"\s*\z') {
    throw 'Expected a hook-free, dependency-free Framework233-BlackEngine package'
}
$version=$Matches[1]
Check-Local "$source/src"
$files=[Collections.Generic.Dictionary[string,byte[]]]::new([StringComparer]::OrdinalIgnoreCase)
$total=0
foreach ($path in [IO.Directory]::EnumerateFileSystemEntries("$source/src")) {
    if ([IO.File]::GetAttributes($path) -band ([IO.FileAttributes]::ReparsePoint -bor [IO.FileAttributes]::Directory)) {
        throw "Linked or nested framework entry: $path"
    }
    $name=[IO.Path]::GetFileName($path)
    if ([IO.Path]::GetExtension($name) -ine '.wang') {continue}
    if ($name -cnotmatch '\A[a-zA-Z_][a-zA-Z0-9_-]*\.wang\z' -or $name -match '^(CON|PRN|AUX|NUL|COM\d|LPT\d)\.') {
        throw "Invalid framework source name: $name"
    }
    $data=Read-Local $path 4MB
    $total+=$data.Length
    if ($total -gt 16MB -or $files.Count -ge 512) {throw 'Framework exceeds import limits'}
    $files.Add($name,$data)
}
if ($files.Keys -cnotcontains 'Lib.wang') {throw 'Missing framework src/Lib.wang'}
if ($PSCmdlet.ParameterSetName -eq 'Read') {
    # Fingerprint these exact bytes, not a second traversal of the module tree.
    return [pscustomobject]@{Version=$version;Files=$files;Root="$source/src"}
}

# Validate the complete snapshot before publishing anything. The project
# manifest, tooling, upgrade metadata and editor code never enter this stage.
$Stage=(Get-Item -LiteralPath $Stage -Force).FullName
Check-Local $Stage
if ($Project -eq $Stage -or [IO.Path]::Exists("$Stage/vendor")) {throw 'Expected fresh framework stage'}
$manifest="$Stage/wang.toml"
# Gameplay-only stages don't yet have the engine manifest.
$profile=[IO.File]::ReadAllText("$PSScriptRoot/../wang.toml")
if ([IO.Path]::Exists($manifest)) {
    if ($utf.GetString((Read-Local $manifest 4MB)).TrimStart([char]0xfeff) -cne $profile) {
        throw 'Expected a clean BlackEngine player manifest'
    }
}
# The source engine pins Spine2D in its own lock. Full binds the same SDK
# locally. Neither dependency belongs in the offline framework stage, where
# an imported project's Spine runtime already has a project-local SDK.
$table='[dependencies]'
$sections=$profile.Split($table,[StringSplitOptions]::None)
if ($sections.Count -ne 2 -or $sections[1].Trim() -cnotin @(
        'spine2d = { git = "https://github.com/neko233-com/BlackEngine-Spine2D", branch = "main" }',
        'spine2d = { path = "packages/BlackEngine-Spine2D" }')) {
    throw 'Expected the engine Spine2D dependency only'
}
$profile=$sections[0]+$table
$dest="$Stage/$vendor"
[void][IO.Directory]::CreateDirectory("$dest/src")
foreach ($name in $files.Keys) { [IO.File]::WriteAllBytes("$dest/src/$name",$files[$name]) }
$header=@('[package]','name = "Framework233-BlackEngine"',('version = "'+$version+'"'),'entry = "src/Lib.wang"')
[IO.File]::WriteAllLines("$dest/wang.toml",$header,$utf)
$dependency='fw = { path = "'+$vendor+'" }'
[IO.File]::WriteAllText($manifest,$profile.TrimEnd()+[char]10+$dependency+[char]10,$utf)
