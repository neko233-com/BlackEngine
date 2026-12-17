#requires -Version 7.5
# A project build must carry its authoring scene even with a different selected group.
param([Parameter(Mandatory)][string]$Project,[string]$AssetGroup)
$ErrorActionPreference='Stop'
$root=(Get-Item -LiteralPath $Project -Force).FullName
foreach ($part in '','blackengine.project.json','assets','assets/game.graph.json') {
    $entry=Get-Item -LiteralPath (Join-Path $root $part) -Force
    if ($entry.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Linked project graph: $part" }
    if ($part -eq 'blackengine.project.json' -and ($entry.PSIsContainer -or $entry.Length -gt 16384)) { throw 'Invalid project manifest' }
}
$raw=Get-Content -LiteralPath "$root/blackengine.project.json" -Raw
$json=[Text.Json.JsonDocument]::Parse($raw)
try {
    $keys=[Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($field in $json.RootElement.EnumerateObject()) {
        if (!$keys.Add($field.Name)) { throw "Duplicate manifest property: $($field.Name)" }
    }
} finally { $json.Dispose() }
$manifest=$raw | ConvertFrom-Json -AsHashtable -DateKind String -NoEnumerate
if ($manifest -isnot [Collections.IDictionary]) { throw 'Invalid project manifest' }
if ($manifest['format'] -cne 'blackengine.project/1' -or $manifest['graph'] -isnot [string] -or $manifest.graph -cne 'assets/game.graph.json') {
    throw 'Invalid project graph path'
}
if ($manifest.Contains('scene')) {
    if ($manifest.scene -isnot [string] -or $manifest.scene -cne 'assets/main.scene') { throw 'Invalid project startup scene' }
    $scene=$manifest.scene
} else {
    if ([IO.Path]::Exists("$root/assets/main.scene")) { throw 'Missing project startup scene declaration' }
    $scene='assets/game.scene.json'
}
$plan=& "$PSScriptRoot/read-graph.ps1" -Graph "$root/assets/game.graph.json" -AssetGroup $AssetGroup
if ($plan.Default -cne 'main') { throw 'Project graph must default to main' }
$slots=$plan.Slots['main']
$expected=[IO.Path]::GetFullPath("$root/$scene")
if ($plan.Assets[$slots.scene].Value -cne $expected) { throw "Project main package must bind $scene" }
$plan.MainScene=$expected
$plan.MainTint=$plan.Assets[$slots.rgb].Value
return $plan
