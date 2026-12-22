#requires -Version 7.5
<#
.SYNOPSIS
Print the checked local Wang dependency graph as validated JSON.
.DESCRIPTION
Wraps `wang package-graph --json` with strict JSON validation (no duplicate keys,
ok=true, known format, every import target resolves). Never evaluates project code.
Exit codes: 0 valid graph, 2 invalid arguments or compiler failure.
#>
param(
    [string]$Path = ".",
    [switch]$Portable,
    [switch]$Declarations,
    [string]$OutFile,
    [string]$WangExe
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/wang.ps1"

if ([string]::IsNullOrWhiteSpace($Path)) { throw 'Expected package path' }
if ($Path.Length -gt 1024) { throw 'Package path too long' }
$resolved = [IO.Path]::GetFullPath($Path, (Get-Location).Path)
if (![IO.Directory]::Exists($resolved)) { throw "Package directory not found: $Path" }

$wang = Get-Wang -WangExe $WangExe
$argv = @('package-graph', $resolved, '--json')
if ($Portable) { $argv += '--portable' }
if ($Declarations) { $argv += '--declarations' }
try {
    $output = @(Invoke-BeProcess $wang $argv 120 -SlotWaitSeconds 30)
} catch {
    throw "wang package-graph failed: $($_.Exception.Message)"
}
$text = ($output -join "`n").Trim()
if (!$text) { throw 'wang package-graph produced no JSON' }

# Strict parse: duplicate keys, wrong shape, or broken references are failures.
$opts = [Text.Json.JsonDocumentOptions]::new()
$opts.MaxDepth = 128
$doc = [Text.Json.JsonDocument]::Parse($text, $opts)
try {
    $root = $doc.RootElement
    if ($root.ValueKind -ne [Text.Json.JsonValueKind]::Object) { throw 'Graph JSON root must be an object' }
    $seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $format = $null
    $ok = $null
    $graph = $null
    foreach ($prop in $root.EnumerateObject()) {
        if (!$seen.Add($prop.Name)) { throw "Duplicate graph property: $($prop.Name)" }
        switch ($prop.Name) {
            'format' { $format = $prop.Value.GetString() }
            'ok' { if ($prop.Value.ValueKind -ne [Text.Json.JsonValueKind]::True -and $prop.Value.ValueKind -ne [Text.Json.JsonValueKind]::False) { throw 'Graph ok must be boolean' }; $ok = $prop.Value.GetBoolean() }
            'graph' { $graph = $prop.Value.Clone() }
        }
    }
    $expected = if ($Portable) { 'wang-package-graph/portable-1' } elseif ($Declarations) { 'wang-package-graph/declarations-1' } else { 'wang-package-graph/1' }
    if ($format -cne $expected) { throw "Unexpected graph format: $format (expected $expected)" }
    if ($null -eq $ok) { throw 'Graph JSON missing ok' }
    if (!$ok) { throw 'wang package-graph reported ok=false' }
    if ($null -eq $graph -or $graph.ValueKind -ne [Text.Json.JsonValueKind]::Object) { throw 'Graph JSON missing graph object' }

    if ($Portable) {
        # Portable graphs use location identities instead of opaque ids.
        $identities = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        function Get-PortableKey([Text.Json.JsonElement]$Identity) {
            $rootProbe = [Text.Json.JsonElement]::new()
            $rootVal = if ($Identity.TryGetProperty('root', [ref]$rootProbe)) { $rootProbe.GetString() } else { '' }
            return $Identity.GetProperty('kind').GetString() + '|' + $rootVal + '|' + $Identity.GetProperty('file').GetString()
        }
        foreach ($m in $graph.GetProperty('modules').EnumerateArray()) {
            $key = Get-PortableKey ($m.GetProperty('identity'))
            if (!$identities.Add($key)) { throw "Duplicate portable module identity: $key" }
        }
        $entryKey = Get-PortableKey ($graph.GetProperty('entry'))
        if (!$identities.Contains($entryKey)) { throw "Portable entry module not found: $entryKey" }
        foreach ($m in $graph.GetProperty('modules').EnumerateArray()) {
            $owner = Get-PortableKey ($m.GetProperty('identity'))
            foreach ($imp in $m.GetProperty('imports').EnumerateArray()) {
                $target = $imp.GetProperty('target')
                if ($target.ValueKind -eq [Text.Json.JsonValueKind]::Null) { continue }
                $targetKey = Get-PortableKey $target
                if (!$identities.Contains($targetKey)) { throw "Portable module $owner references unknown target $targetKey" }
            }
        }
    } else {
        $packageIds = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        $moduleIds = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        foreach ($p in $graph.GetProperty('packages').EnumerateArray()) {
            $id = $p.GetProperty('id').GetString()
            if (!$packageIds.Add($id)) { throw "Duplicate package id: $id" }
            foreach ($field in 'root','name','version','lock_sha256') {
                $probe = [Text.Json.JsonElement]::new()
                if (!$p.TryGetProperty($field, [ref]$probe)) { throw "Package $id missing $field" }
            }
        }
        foreach ($m in $graph.GetProperty('modules').EnumerateArray()) {
            $id = $m.GetProperty('id').GetString()
            if (!$moduleIds.Add($id)) { throw "Duplicate module id: $id" }
            $kindProbe = [Text.Json.JsonElement]::new()
            $kind = if ($m.TryGetProperty('kind', [ref]$kindProbe)) { $kindProbe.GetString() } else { '' }
            $pkg = $m.GetProperty('package').GetString()
            if ($null -ne $pkg) {
                if (!$packageIds.Contains($pkg)) { throw "Module $id references unknown package $pkg" }
            } elseif ($kind -ceq 'local') {
                throw "Local module $id missing package"
            }
        }
        foreach ($m in $graph.GetProperty('modules').EnumerateArray()) {
            $id = $m.GetProperty('id').GetString()
            foreach ($imp in $m.GetProperty('imports').EnumerateArray()) {
                $target = $imp.GetProperty('target').GetString()
                if (!$moduleIds.Contains($target)) { throw "Module $id references unknown target $target" }
            }
        }
        $entry = $graph.GetProperty('entry').GetString()
        if (!$moduleIds.Contains($entry)) { throw "Entry module $entry not found in graph" }
    }

    if ($OutFile) {
        if ($OutFile.Length -gt 1024) { throw 'OutFile path too long' }
        $full = [IO.Path]::GetFullPath($OutFile, (Get-Location).Path)
        $dir = [IO.Path]::GetDirectoryName($full)
        if ($dir -and ![IO.Directory]::Exists($dir)) { [void][IO.Directory]::CreateDirectory($dir) }
        [IO.File]::WriteAllText($full, $text + "`n", [Text.UTF8Encoding]::new($false))
    }
    Write-Output $text
} finally {
    $doc.Dispose()
}
