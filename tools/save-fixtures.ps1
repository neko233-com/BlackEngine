# Shared save-codec fixture/assertions for cross-platform suites.
function New-SaveCodecFixture([string]$Root) {
    $dir = Join-Path $Root 'build/cross-save-fixture'
    if (Test-Path -LiteralPath $dir) { Remove-Item -LiteralPath $dir -Recurse -Force }
    [void][IO.Directory]::CreateDirectory($dir)
    $utf8 = [Text.UTF8Encoding]::new($false)
    $plain = ('{"player":"neko","gold":12345,"inventory":["sword","potion","potion","potion"]}' + "`n") * 8
    [IO.File]::WriteAllText((Join-Path $dir 'save.json'), $plain, $utf8)
    return @{
        Key = '000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f'
        WrongKey = 'ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff'
        Input = 'build/cross-save-fixture/save.json'
        Sealed = 'build/cross-save-fixture/save.besv'
        Decoded = 'build/cross-save-fixture/save.out.json'
        BadOut = 'build/cross-save-fixture/save.bad.out'
        InputBytes = $utf8.GetByteCount($plain)
        InputSha = (Get-FileHash -LiteralPath (Join-Path $dir 'save.json') -Algorithm SHA256).Hash.ToLowerInvariant()
    }
}
function Assert-SaveCodecSummary([string]$Output, [string]$Action, [int]$Bytes, [string]$Sha) {
    $line = @($Output -split "`r?`n" | Where-Object { $_.Trim().StartsWith('{') } | Select-Object -Last 1)
    if ($line.Count -ne 1) { throw "Missing save summary: $Output" }
    $o = $line[0].Trim() | ConvertFrom-Json
    if ($o.format -cne 'blackengine.save-codec/1' -or !$o.ok -or $o.action -cne $Action -or $o.outputBytes -ne $Bytes -or $o.sha256 -cne $Sha) {
        throw "Wrong save summary: $($line[0])"
    }
}
