# Shared LZ4 raw-block fixture and assertions for host/cross-platform suites.
function New-Lz4Fixture([string]$Root) {
    $dir = Join-Path $Root 'build/cross-lz4-fixture'
    if (Test-Path -LiteralPath $dir) {
        $item = Get-Item -LiteralPath $dir
        if (!($item.Attributes -band [IO.FileAttributes]::Directory)) { throw "LZ4 fixture is not a directory: $dir" }
        if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Refusing linked LZ4 fixture: $dir" }
        Remove-Item -LiteralPath $dir -Recurse -Force
    }
    [void][IO.Directory]::CreateDirectory($dir)
    $text = "BlackEngine LZ4 block codec. BlackEngine LZ4 block codec. BlackEngine LZ4 block codec.`n0123456789abcdefghijklmnopqrstuvwxyz`n"
    [IO.File]::WriteAllText((Join-Path $dir 'input.txt'), $text, [Text.UTF8Encoding]::new($false))
    $inputSha = (Get-FileHash -LiteralPath (Join-Path $dir 'input.txt') -Algorithm SHA256).Hash.ToLowerInvariant()
    return @{
        Dir = $dir
        InputRel = 'build/cross-lz4-fixture/input.txt'
        PackedRel = 'build/cross-lz4-fixture/out.lz4'
        DecodedRel = 'build/cross-lz4-fixture/out.txt'
        BadOutRel = 'build/cross-lz4-fixture/bad.out'
        InputBytes = 124
        PackedBytes = 74
        InputSha256 = $inputSha
        PackedSha256 = '8303d0d4e0b602540bc99d37f705876280768760a103f0f78e03315230a19ec4'
    }
}
function Assert-Lz4PackedSummary([string]$Output, [hashtable]$Fixture) {
    $line = @($Output -split "`r?`n" | Where-Object { $_.Trim().StartsWith('{') } | Select-Object -Last 1)
    if ($line.Count -ne 1) { throw "Missing LZ4 compress summary: $Output" }
    $o = $line[0].Trim() | ConvertFrom-Json -DateKind String
    if ($o.format -cne 'blackengine.lz4/1' -or !$o.ok -or $o.action -cne 'compress' -or
        $o.inputBytes -ne $Fixture.InputBytes -or $o.outputBytes -ne $Fixture.PackedBytes -or
        $o.sha256 -cne $Fixture.PackedSha256) { throw "Wrong LZ4 compress summary: $($line[0])" }
}
function Assert-Lz4DecodedSummary([string]$Output, [hashtable]$Fixture) {
    $line = @($Output -split "`r?`n" | Where-Object { $_.Trim().StartsWith('{') } | Select-Object -Last 1)
    if ($line.Count -ne 1) { throw "Missing LZ4 decompress summary: $Output" }
    $o = $line[0].Trim() | ConvertFrom-Json -DateKind String
    if ($o.format -cne 'blackengine.lz4/1' -or !$o.ok -or $o.action -cne 'decompress' -or
        $o.inputBytes -ne $Fixture.PackedBytes -or $o.outputBytes -ne $Fixture.InputBytes -or
        $o.sha256 -cne $Fixture.InputSha256) { throw "Wrong LZ4 decompress summary: $($line[0])" }
}
