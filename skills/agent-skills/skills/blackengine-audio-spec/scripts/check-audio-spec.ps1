#requires -Version 7.5
<#
Validate the three BlackEngine audio config tables (bgm/voice/sfx), naming, placeholder policy
and registered mp3 files.
#>
param(
    [string]$Project = '.'
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

function Fail([string]$Message, [int]$Code = 2) {
    [ordered]@{ schema = 'blackengine.audio-spec-check/1'; ok = $false; error = $Message } | ConvertTo-Json -Compress -Depth 6
    exit $Code
}

if (![IO.Directory]::Exists($Project)) { Fail "project directory not found: $Project" }
$projectRoot = [IO.Path]::GetFullPath($Project)

$tables = @(
    @{ kind = 'bgm';   file = 'data/audio/bgm.json' },
    @{ kind = 'voice'; file = 'data/audio/voice.json' },
    @{ kind = 'sfx';   file = 'data/audio/sfx.json' }
)
$errors = [Collections.Generic.List[string]]::new()
$warnings = [Collections.Generic.List[string]]::new()
$ids = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
$files = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
$itemCount = 0

function Test-Mp3Header([string]$Path) {
    $fs = [IO.File]::OpenRead($Path)
    try {
        $head = New-Object byte[] 10
        $read = $fs.Read($head, 0, 10)
        if ($read -lt 4) { return $false }
        if ($head[0] -eq 0x49 -and $head[1] -eq 0x44 -and $head[2] -eq 0x33) { return $true } # "ID3"
        if ($head[0] -eq 0xFF -and (($head[1] -band 0xE0) -eq 0xE0)) { return $true } # frame sync
        return $false
    } finally { $fs.Dispose() }
}

foreach ($t in $tables) {
    $kind = $t.kind
    $rel = $t.file
    $path = Join-Path $projectRoot $rel
    if (![IO.File]::Exists($path)) { $errors.Add("${rel}: audio config table is missing"); continue }
    try {
        $doc = Get-Content -LiteralPath $path -Raw | ConvertFrom-Json -AsHashtable -DateKind String
    } catch {
        $errors.Add("${rel}: invalid JSON: $($_.Exception.Message)"); continue
    }
    $wantFormat = "blackengine.audio.$kind/1"
    $wantPrefix = "${kind}_"
    $wantDir = "assets/audio/$kind"
    if ([string]$doc['format'] -cne $wantFormat) { $errors.Add("${rel}: format must be $wantFormat") }
    if ([string]$doc['kind'] -cne $kind) { $errors.Add("${rel}: kind must be $kind") }
    if ([string]$doc['prefix'] -cne $wantPrefix) { $errors.Add("${rel}: prefix must be $wantPrefix") }
    if ([string]$doc['dir'] -cne $wantDir) { $errors.Add("${rel}: dir must be $wantDir") }
    if ([string]$doc['formatFile'] -cne 'mp3') { $errors.Add("${rel}: formatFile must default to mp3") }
    if ($null -eq $doc['items'] -or @($doc['items']).Count -eq 0) { $errors.Add("${rel}: items must contain at least one entry"); continue }
    $idx = 0
    foreach ($it in @($doc['items'])) {
        $idx++
        $itemCount++
        if ($it -isnot [System.Collections.IDictionary]) { $errors.Add("${rel} #${idx}: item is not an object"); continue }
        $id = [string]$it['id']
        if ($id -notmatch '\A([a-z0-9]+)_([a-z0-9]+)_([a-z0-9]+)\z') {
            $errors.Add("${rel} #${idx}: invalid id '$id' (want ${kind}_{module}_{uid})"); continue
        }
        if ($Matches[1] -cne $kind) { $errors.Add("${rel}: id '$id' must use prefix '${kind}_'") }
        if (-not $ids.Add($id)) { $errors.Add("${rel}: duplicate audio id across tables: $id") }
        $file = ([string]$it['file']).Replace('\', '/')
        if ([string]::IsNullOrWhiteSpace($file) -or $file.Contains('..') -or [IO.Path]::IsPathRooted($file)) {
            $errors.Add("${rel}: $id file must be project-relative without '..'"); continue
        }
        if (-not $file.StartsWith("$wantDir/", [StringComparison]::Ordinal) -or !$file.EndsWith('.mp3', [StringComparison]::OrdinalIgnoreCase)) {
            $errors.Add("${rel}: $id file must be under $wantDir/ and use .mp3: $file")
        }
        if ([IO.Path]::GetFileName($file) -cne "$id.mp3") { $errors.Add("${rel}: $id file name must be $id.mp3 (got $(Split-Path $file -Leaf))") }
        if (-not $files.Add($file)) { $errors.Add("${rel}: duplicate audio file registration: $file") }
        $usage = [string]$it['usage']
        $venue = [string]$it['venue']
        if ([string]::IsNullOrWhiteSpace($usage)) { $errors.Add("${rel}: $id missing usage (使用画面)") }
        if ([string]::IsNullOrWhiteSpace($venue)) { $errors.Add("${rel}: $id missing venue (场地)") }
        if ($null -eq $it['placeholder'] -or $it['placeholder'] -isnot [bool]) { $errors.Add("${rel}: $id placeholder must be boolean") }
        $placeholder = ($it['placeholder'] -eq $true)
        if ($null -eq $it['loop'] -or $it['loop'] -isnot [bool]) { $errors.Add("${rel}: $id loop must be boolean") }
        $status = [string]$it['status']
        if ($status -cnotin @('todo', 'done')) { $errors.Add("${rel}: $id status must be todo or done (got '$status')") }
        if ($placeholder -and $status -ceq 'done') { $warnings.Add("${rel}: $id status=done but placeholder=true ([x]/done only notes delivery, not verification)") }
        if ($it.Contains('durationSec') -and $null -ne $it['durationSec']) {
            try { if ([double]$it['durationSec'] -le 0) { $errors.Add("${rel}: $id durationSec must be positive") } } catch { $errors.Add("${rel}: $id durationSec must be a number") }
        }
        $full = Join-Path $projectRoot $file
        $exists = [IO.File]::Exists($full)
        if ($placeholder) {
            if (!$exists) { $warnings.Add("${rel}: $id placeholder file not delivered yet: $file") }
            elseif (!(Test-Mp3Header $full)) { $errors.Add("${rel}: $id existing placeholder file is not an mp3: $file") }
        } else {
            if (!$exists) { $errors.Add("${rel}: $id placeholder=false but file is missing: $file") }
            elseif (!(Test-Mp3Header $full)) { $errors.Add("${rel}: $id is not a valid mp3 (missing ID3/MPEG frame sync): $file") }
        }
    }
}

$report = [ordered]@{
    schema = 'blackengine.audio-spec-check/1'; ok = ($errors.Count -eq 0); project = $projectRoot
    tables = @($tables | ForEach-Object { $_.file }); itemCount = $itemCount
    errors = @($errors); warnings = @($warnings)
}
$report | ConvertTo-Json -Compress -Depth 6
if ($errors.Count -gt 0) { exit 1 }
exit 0
