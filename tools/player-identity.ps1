#requires -Version 7.5
# Project-owned data only. Do not derive identity from a title, path, or git remote.
[CmdletBinding(DefaultParameterSetName='Read')]
param(
    [Parameter(Mandatory,ParameterSetName='Read')]
    [Parameter(Mandatory,ParameterSetName='Init')][string]$Project,
    [Parameter(Mandatory,ParameterSetName='Init')][switch]$Initialize,
    [Parameter(ParameterSetName='Read')][switch]$RequireGraph,
    [Parameter(ParameterSetName='Init')]
    [Parameter(Mandatory,ParameterSetName='Id')][string]$ApplicationId,
    [Parameter(Mandatory,ParameterSetName='Check')][System.Collections.IDictionary]$Identity
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
function Assert-ApplicationId([object]$Id) {
    if ($Id -isnot [string] -or $Id.Length -gt 96 -or
        $Id -cnotmatch '\A[a-z][a-z0-9]{0,31}(?:\.[a-z][a-z0-9]{0,31}){2,}\z' -or
        $Id -cmatch '\A(?:aux|con|prn|nul|com[1-9]|lpt[1-9]|android)\.' -or
        $Id -cin 'com.neko233.blackengine.game','com.neko233.blackengine.player') {
        throw 'Invalid applicationId: use a unique lower-case reverse DNS identifier (at least three parts)'
    }
}
if ($PSCmdlet.ParameterSetName -eq 'Id') {
    Assert-ApplicationId $ApplicationId
    return $ApplicationId
}
function Resolve-Player([object]$Id,[object]$Version,[object]$Build,[object]$Title) {
    Assert-ApplicationId $Id
    if ($Version -isnot [string] -or $Version -cnotmatch '\A([1-9][0-9]{0,2})\.(0|[1-9][0-9]{0,2})\.(0|[1-9][0-9]{0,4})\z' -or
        [int]$Matches[1] -gt 255 -or [int]$Matches[2] -gt 255 -or [int]$Matches[3] -gt 65535) {
        throw 'Invalid version: expected major.minor.patch within 1.0.0 to 255.255.65535'
    }
    if (($Build -isnot [int] -and $Build -isnot [long]) -or $Build -lt 1 -or $Build -gt 9999) {
        throw 'Invalid build: expected an integer in 1..9999'
    }
    if ($Title -isnot [string] -or [string]::IsNullOrWhiteSpace($Title) -or $Title.Length -gt 80 -or
        $Title -match '[\p{Cc}\p{Zl}\p{Zp}]') { throw 'Invalid player title' }
    return [ordered]@{applicationId=$Id;version=$Version;build=[int]$Build;title=$Title}
}
if ($PSCmdlet.ParameterSetName -eq 'Check') {
    if (($Identity.psbase.Keys | Sort-Object) -join ',' -cne 'applicationId,build,title,version') { throw 'Invalid identity fields' }
    return Resolve-Player $Identity.applicationId $Identity.version $Identity.build $Identity.title
}
$root = Get-Item -LiteralPath $Project -Force
if (!$root.PSIsContainer -or $root.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Expected a project directory, not a link' }
$Project = $root.FullName
$manifest = Get-Item -LiteralPath "$Project/blackengine.project.json" -Force
if ($manifest.PSIsContainer -or $manifest.LinkType -or $manifest.Length -gt 16384) {
    throw 'Expected a BlackEngine project'
}
$info = Get-Content -Raw -LiteralPath $manifest.FullName | ConvertFrom-Json -AsHashtable
if ($info['format'] -cne 'blackengine.project/1') { throw 'Expected a BlackEngine project' }
if ($RequireGraph) {
    if (![string]::Equals($info['graph'],'assets/game.graph.json',[StringComparison]::Ordinal)) { throw 'Invalid project graph path' }
    foreach ($part in 'assets','assets/game.graph.json') {
        $entry = Get-Item -Force -LiteralPath "$Project/$part"
        if ($entry.LinkType -or $entry.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Linked project graph: $part" }
    }
}
$settings = & "$PSScriptRoot/read-game-settings.ps1" -Project $Project
$path = Join-Path $Project 'player.settings.json'
if ($Initialize) {
    if (!$PSBoundParameters.ContainsKey('ApplicationId')) { $ApplicationId='com.neko233.games.g'+[guid]::NewGuid().ToString('N').Substring(0,24) }
    $result = Resolve-Player $ApplicationId '1.0.0' 1 $settings.title
    $text = [ordered]@{format='be.player/1';applicationId=$result.applicationId;version=$result.version;build=$result.build} | ConvertTo-Json
    $tmp = Join-Path $Project ('.be-player-'+[guid]::NewGuid().ToString('N'))
    try {
        [IO.File]::WriteAllText($tmp,$text+[char]10)
        [IO.File]::Move($tmp,$path,$false)
    } finally { [IO.File]::Delete($tmp) }
    return $result
}
if (![IO.File]::Exists($path)) { throw 'Missing player.settings.json; initialize this project explicitly with tools/player-identity.ps1 -Project <path> -Initialize' }
$file = Get-Item -LiteralPath $path -Force
if ($file.LinkType -or $file.Attributes -band [IO.FileAttributes]::ReparsePoint -or $file.Length -gt 4096) { throw 'Linked or oversize player.settings.json' }
$source = [IO.File]::ReadAllBytes($path)
$doc = [Text.Json.JsonDocument]::Parse([ReadOnlyMemory[byte]]$source)
try {
    $fields = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($p in $doc.RootElement.EnumerateObject()) {
        if (!$fields.Add($p.Name) -or $p.Name -cnotin 'format','applicationId','version','build') { throw "Unexpected or duplicate player setting: $($p.Name)" }
    }
    if ($fields.Count -ne 4 -or ![string]::Equals($doc.RootElement.GetProperty('format').GetString(),'be.player/1',[StringComparison]::Ordinal)) {
        throw 'Expected be.player/1 fields'
    }
    $id = $doc.RootElement.GetProperty('applicationId').GetString()
    $version = $doc.RootElement.GetProperty('version').GetString()
    $build = $doc.RootElement.GetProperty('build').GetInt32()
    return Resolve-Player $id $version $build $settings.title
} finally { $doc.Dispose() }
