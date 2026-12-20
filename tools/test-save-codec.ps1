#requires -Version 7.5
# Host-native save codec regression: LZ4 + AES-256-CBC + HMAC-SHA256.
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/wang.ps1"
$root = Split-Path -Parent $PSScriptRoot
$wang = Get-Wang
$out = Join-Path $root 'build/save-codec-host/blackengine'
if ($IsWindows) { $out += '.exe' }
& $wang build-bin (Join-Path $root 'src/tools/SaveCodec.wang') --no-plugins -o (Split-Path -Parent $out) | Out-Host
if ($LASTEXITCODE -ne 0 -or !(Test-Path -LiteralPath $out -PathType Leaf)) { throw 'Failed to build SaveCodec' }
$dir = Join-Path $root 'build/save-codec-fixture'
if (Test-Path -LiteralPath $dir) { Remove-Item -LiteralPath $dir -Recurse -Force }
[void][IO.Directory]::CreateDirectory($dir)
$utf8 = [Text.UTF8Encoding]::new($false)
$plain = ('{"player":"neko","gold":12345,"inventory":["sword","potion","potion","potion"]}' + "`n") * 8
$input = Join-Path $dir 'save.json'
$sealed = Join-Path $dir 'save.besv'
$decoded = Join-Path $dir 'save.out.json'
$bad = Join-Path $dir 'save.bad'
$badOut = Join-Path $dir 'save.bad.out'
[IO.File]::WriteAllText($input, $plain, $utf8)
$key = '000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f'
$wrongKey = 'ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff'
$inputSha = (Get-FileHash -LiteralPath $input -Algorithm SHA256).Hash.ToLowerInvariant()
$enc = @(& $out encrypt $key $input $sealed 2>&1) -join "`n"
if ($LASTEXITCODE -ne 0) { throw "Save encrypt failed: $enc" }
$encJson = $enc.Trim() | ConvertFrom-Json
if ($encJson.format -cne 'blackengine.save-codec/1' -or !$encJson.ok -or $encJson.action -cne 'encrypt') { throw "Bad encrypt summary: $enc" }
$sealedBytes = (Get-Item -LiteralPath $sealed).Length
if ($sealedBytes -ge $utf8.GetByteCount($plain) -or $sealedBytes -lt 112) { throw "Unexpected sealed size: $sealedBytes" }
$dec = @(& $out decrypt $key $sealed $decoded 2>&1) -join "`n"
if ($LASTEXITCODE -ne 0) { throw "Save decrypt failed: $dec" }
$decJson = $dec.Trim() | ConvertFrom-Json
if ($decJson.format -cne 'blackengine.save-codec/1' -or !$decJson.ok -or $decJson.action -cne 'decrypt') { throw "Bad decrypt summary: $dec" }
if ((Get-FileHash -LiteralPath $decoded -Algorithm SHA256).Hash.ToLowerInvariant() -cne $inputSha) { throw 'Save roundtrip mismatch' }
$badKey = @(& $out decrypt $wrongKey $sealed $badOut 2>&1) -join "`n"
if ($LASTEXITCODE -eq 0 -or $badKey -notmatch 'authentication failed') { throw "Wrong key accepted: $badKey" }
if (Test-Path -LiteralPath $badOut) { throw 'Wrong key wrote output' }
$bytes = [IO.File]::ReadAllBytes($sealed)
$bytes[100] = $bytes[100] -bxor 1
[IO.File]::WriteAllBytes($bad, $bytes)
$tamper = @(& $out decrypt $key $bad $badOut 2>&1) -join "`n"
if ($LASTEXITCODE -eq 0 -or $tamper -notmatch 'authentication failed') { throw "Tampered ciphertext accepted: $tamper" }
if (Test-Path -LiteralPath $badOut) { throw 'Tampered ciphertext wrote output' }
$badHex = @(& $out encrypt 'zz' $input $badOut 2>&1) -join "`n"
if ($LASTEXITCODE -eq 0 -or $badHex -notmatch 'Invalid key') { throw "Bad key input accepted: $badHex" }
[ordered]@{
    format = 'blackengine.save-codec-test/1'; ok = $true
    exeBytes = (Get-Item -LiteralPath $out).Length
    inputBytes = $utf8.GetByteCount($plain); sealedBytes = $sealedBytes
    roundtripSha256 = $inputSha; rejections = 3
} | ConvertTo-Json -Compress
