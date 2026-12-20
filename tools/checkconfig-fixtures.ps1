# Shared CheckConfig fixture: a one-row offline JSON table in its own working directory.
function New-CheckConfigFixture([string]$Root) {
    $dirRel = 'build/cross-check-config'
    $dir = Join-Path $Root $dirRel
    if (Test-Path -LiteralPath $dir) {
        $item = Get-Item -LiteralPath $dir
        if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Refusing linked fixture directory: $dir" }
        Remove-Item -LiteralPath $dir -Recurse -Force
    }
    [void][IO.Directory]::CreateDirectory($dir)
    $text = '[{"id":"01","label":"Sword","cost":12.5,"trade":true}]'
    $full = Join-Path $dir 'items.json'
    [IO.File]::WriteAllText($full, $text, [Text.UTF8Encoding]::new($false))
    return [ordered]@{
        Dir = $dirRel
        Sha256 = (Get-FileHash -LiteralPath $full -Algorithm SHA256).Hash.ToLowerInvariant()
        Rows = 1
    }
}
function Assert-CheckConfigSummary([string]$Json, [string]$Sha256) {
    $line = ($Json -split "`n" | Where-Object { $_ -match '"schema":"blackengine\.table/1"' } | Select-Object -Last 1)
    if (!$line) { throw "Missing CheckConfig JSON line: $Json" }
    $o = $line.Trim() | ConvertFrom-Json -DateKind String
    if ($o.schema -cne 'blackengine.table/1' -or $o.sha256 -cne $Sha256 -or $o.rows -ne 1 -or
        $o.index_ms -isnot [long] -or $o.index_ms -lt 0) {
        throw "Unexpected CheckConfig summary: $line"
    }
}