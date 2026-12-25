#requires -Version 7.7
# Offline deterministic verification for tools/github-mirror.ps1 and ensure-vbuilder wiring.
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$root = Split-Path $PSScriptRoot -Parent
$script = Join-Path $PSScriptRoot 'github-mirror.ps1'
$ensure = Join-Path $PSScriptRoot 'ensure-vbuilder.ps1'
$base = Join-Path $root ('build/github-mirror-tests/' + [Guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($base)
$passed = 0

function Invoke-Mirror([string[]]$MirrorArgs) {
    $pwshBin = Join-Path $PSHOME $(if ($IsWindows) { 'pwsh.exe' } else { 'pwsh' })
    $out = @(& $pwshBin -NoProfile -NonInteractive -File $script @MirrorArgs 2>&1 | ForEach-Object { [string]$_ })
    $json = @($out | Where-Object { $_.Trim().StartsWith('{') } | Select-Object -Last 1)
    if ($LASTEXITCODE -ne 0 -or $json.Count -ne 1) {
        throw "Expected one JSON line from github-mirror.ps1 $($MirrorArgs -join ' '), got: $($out -join ' | ')"
    }
    return $json[0] | ConvertFrom-Json -DateKind String
}
function Refuse([string[]]$MirrorArgs, [string]$Pattern) {
    try { $null = Invoke-Mirror $MirrorArgs } catch {
        if ($_.Exception.Message -notmatch $Pattern) { throw "Unexpected error (wanted $Pattern): $($_.Exception.Message)" }
        return
    }
    throw "Expected refusal matching: $Pattern"
}
function Invoke-GitRaw([string]$Dir, [string[]]$GitArgs) {
    Push-Location -LiteralPath $Dir
    try {
        $lines = @(& git @GitArgs 2>&1 | ForEach-Object { [string]$_ })
        if ($LASTEXITCODE -ne 0) { throw "git $($GitArgs -join ' ') failed: $($lines -join "`n")" }
        return $lines
    } finally { Pop-Location }
}

try {
    # 1. Translate: >=3 channels, HTTPS only, canonical preserved, env override template.
    $t = Invoke-Mirror @('-Action', 'Translate', '-Url', 'https://github.com/neko233-com/vbuilder.git',
        '-MirrorEnv', 'https://custom.example.org/{url}')
    if ($t.schema -cne 'blackengine.github-mirror/1' -or $t.channelCount -lt 3 -or @($t.channels).Count -lt 3) {
        throw 'Translate must produce at least 3 channels'
    }
    if ($t.canonical -cne 'https://github.com/neko233-com/vbuilder.git') { throw 'Canonical URL mismatch' }
    $urls = @($t.channels | ForEach-Object { $_.url })
    foreach ($u in $urls) {
        if ($u -inotmatch '^https://' -or $u -match '[\s?#@]') { throw "Unsafe translated URL: $u" }
    }
    foreach ($need in @('https://ghfast.top/https://github.com/neko233-com/vbuilder.git',
            'https://gh-proxy.com/https://github.com/neko233-com/vbuilder.git',
            'https://ghproxy.net/https://github.com/neko233-com/vbuilder.git',
            'https://custom.example.org/https://github.com/neko233-com/vbuilder.git')) {
        if ($need -cnotin $urls) { throw "Missing mirror channel: $need" }
    }
    $raw = Invoke-Mirror @('-Action', 'Translate', '-Url', 'https://github.com/neko233-com/vbuilder/raw/main/README.md')
    if ($raw.canonical -cne 'https://github.com/neko233-com/vbuilder/raw/main/README.md') { throw 'Raw file canonical mismatch' }
    $passed += 2

    # 2. Ranking with injected probe timings, failed channels retained at the end.
    $chs = 'direct|{url}|90,fast|https://fast.test/{url}|12,mid|https://mid.test/{url}|45,broken|https://broken.test/{url}|fail'
    $p = Invoke-Mirror @('-Action', 'Probe', '-Channels', $chs)
    $order = @($p.channels | ForEach-Object { $_.name })
    if ($p.fastest -cne 'fast' -or ($order -join ',') -cne 'fast,mid,direct,broken' -or $p.channelCount -ne 4) {
        throw "Probe ranking mismatch: $($order -join ',')"
    }
    $broken = @($p.channels | Where-Object { $_.name -eq 'broken' })[0]
    if ($broken.probeOk -ne $false) { throw 'Injected failed probe was not marked failed' }
    $passed += 2

    # 3. Resolve picks fastest successful channel; falls back when probe fails.
    $r1 = Invoke-Mirror @('-Action', 'Resolve', '-Channels', $chs)
    if ($r1.cloneUrl -cne 'https://fast.test/https://github.com/neko233-com/vbuilder.git') { throw 'Resolve did not choose fastest channel' }
    $chs2 = 'direct|{url}|fail,fast|https://fast.test/{url}|fail,mid|https://mid.test/{url}|25'
    $r2 = Invoke-Mirror @('-Action', 'Resolve', '-Channels', $chs2)
    if ($r2.cloneUrl -cne 'https://mid.test/https://github.com/neko233-com/vbuilder.git') { throw 'Resolve fallback failed' }
    $passed += 2

    # 4. Rejections: non-github, http, credentials, query tokens, ports, <3 channels, bad env.
    Refuse @('-Action', 'Translate', '-Url', 'https://example.com/a/b.git') 'Only canonical https://github.com/'
    Refuse @('-Action', 'Translate', '-Url', 'http://github.com/neko233-com/vbuilder.git') 'Only canonical https://github.com/'
    Refuse @('-Action', 'Translate', '-Url', 'https://user:pass@github.com/neko233-com/vbuilder.git') 'Only canonical https://github.com/'
    Refuse @('-Action', 'Translate', '-Url', 'https://github.com/neko233-com/vbuilder.git?token=abc') 'must not contain'
    Refuse @('-Action', 'Translate', '-Url', 'https://github.com:8443/neko233-com/vbuilder.git') 'Only canonical https://github.com/'
    Refuse @('-Action', 'Translate', '-Url', 'https://github.com/neko233-com/repo.git', '-Channels', 'direct|{url},mirror|https://m.test/{url}') 'at least 3 channels'
    Refuse @('-Action', 'Translate', '-Url', 'https://github.com/neko233-com/repo.git', '-MirrorEnv', 'http://bad.test/{url}') 'plain HTTPS'
    Refuse @('-Action', 'Translate', '-Url', 'https://github.com/neko233-com/repo.git', '-MirrorEnv', 'https://bad.test/{url}?token=x') 'must not contain'
    Refuse @('-Action', 'GitClone', '-Url', 'https://example.com/a/b.git', '-OutFile', (Join-Path $base 'nope')) 'Only canonical https://github.com/'
    Refuse @('-Action', 'GitClone', '-Url', 'https://github.com/neko233-com/vbuilder/raw/main/README.md', '-OutFile', (Join-Path $base 'nope')) 'repository URL'
    $passed += 10

    # 5. Download fallback across ALL channels (local injected channels, canonical URL stays github.com).
    $payload = Join-Path $base 'sample.txt'
    [IO.File]::WriteAllText($payload, 'blackengine-mirror-download-ok', [Text.UTF8Encoding]::new($false))
    $dl = Join-Path $base 'downloaded.txt'
    $localChs = "bad1|$base/missing-one.txt|1,bad2|$base/missing-two.txt|1,good|$payload|2"
    $d = Invoke-Mirror @('-Action', 'Download', '-Url', 'https://github.com/neko233-com/vbuilder/raw/main/README.md',
        '-OutFile', $dl, '-Channels', $localChs, '-AllowLocalTestChannels')
    if (!$d.ok -or $d.mirror -cne 'good' -or @($d.attempts).Count -ne 3 -or
        ([IO.File]::ReadAllText($dl) -cne 'blackengine-mirror-download-ok')) {
        throw "Download fallback mismatch: $($d | ConvertTo-Json -Compress)"
    }
    Refuse @('-Action', 'Download', '-Url', 'https://github.com/neko233-com/vbuilder/raw/main/README.md',
        '-OutFile', (Join-Path $base 'never.txt'),
        '-Channels', "bad1|$base/missing-one.txt|1,bad2|$base/missing-two.txt|1,bad3|$base/missing-three.txt|1",
        '-AllowLocalTestChannels') 'failed across all 3 channels'
    $passed += 2

    # 6. GitClone fallback across ALL channels + canonical origin reset.
    $src = Join-Path $base 'fixture-src'
    $bare = Join-Path $base 'fixture.git'
    [void][IO.Directory]::CreateDirectory($src)
    [IO.File]::WriteAllText((Join-Path $src 'README.md'), "vbuilder mirror fixture`n", [Text.UTF8Encoding]::new($false))
    $null = Invoke-GitRaw $src @('init', '--initial-branch=main')
    $null = Invoke-GitRaw $src @('config', 'user.email', 'test@blackengine.local')
    $null = Invoke-GitRaw $src @('config', 'user.name', 'BlackEngine Test')
    $null = Invoke-GitRaw $src @('add', '.')
    $null = Invoke-GitRaw $src @('commit', '-m', 'v1')
    $null = Invoke-GitRaw $base @('clone', '--bare', $src, $bare)
    $cloneDest = Join-Path $base 'clone-out'
    $cloneChs = "bad1|$base/missing-one.txt|1,bad2|$base/missing-two.txt|2,local|$bare|3"
    $g = Invoke-Mirror @('-Action', 'GitClone', '-Url', 'https://github.com/neko233-com/vbuilder.git',
        '-OutFile', $cloneDest, '-Branch', 'main', '-Channels', $cloneChs, '-AllowLocalTestChannels')
    if (!$g.ok -or $g.mirror -cne 'local' -or @($g.attempts).Count -ne 3 -or
        $g.origin -cne 'https://github.com/neko233-com/vbuilder.git' -or
        !(Test-Path -LiteralPath (Join-Path $cloneDest 'README.md'))) {
        throw "GitClone fallback mismatch: $($g | ConvertTo-Json -Compress)"
    }
    $actualOrigin = (Invoke-GitRaw $cloneDest @('remote', 'get-url', 'origin') | Where-Object { $_.Trim() } | Select-Object -First 1).Trim()
    if ($actualOrigin -cne 'https://github.com/neko233-com/vbuilder.git') { throw "Origin was not reset: $actualOrigin" }
    Refuse @('-Action', 'GitClone', '-Url', 'https://github.com/neko233-com/vbuilder.git',
        '-OutFile', (Join-Path $base 'clone-fail'),
        '-Channels', "bad1|$base/missing-one.txt|1,bad2|$base/missing-two.txt|1,bad3|$base/missing-three.txt|1",
        '-AllowLocalTestChannels') 'failed across all 3 channels'
    $passed += 2

    # 7. ensure-vbuilder -Action Verify stays canonical (or explicit offline error without cloning).
    $sibling = [IO.Path]::GetFullPath((Join-Path $root '../vbuilder'))
    $verify = @(& $ensure -Action Verify -NoBuild 2>&1 | ForEach-Object { [string]$_ })
    $vLine = @($verify | Where-Object { $_.Trim().StartsWith('{') } | Select-Object -Last 1)
    if (Test-Path -LiteralPath (Join-Path $sibling '.git') -PathType Container) {
        if ($vLine.Count -ne 1) { throw "ensure-vbuilder Verify produced no JSON: $($verify -join ' | ')" }
        $v = $vLine[0] | ConvertFrom-Json -DateKind String
        if ($v.schema -cne 'blackengine.vbuilder-ensure/1' -or !$v.ok -or $v.remote -inotmatch '^https://github\.com/neko233-com/vbuilder') {
            throw "ensure-vbuilder Verify unexpected result: $($vLine[0])"
        }
    } else {
        if ($vLine.Count -ne 0 -or ($verify -join ' ') -notmatch 'offline/verify mode') {
            throw "ensure-vbuilder Verify must fail explicitly without cloning: $($verify -join ' | ')"
        }
    }
    $passed++

    [ordered]@{ ok = $true; passed = $passed; suite = 'github-mirror' } | ConvertTo-Json -Compress
} finally {
    if (Test-Path -LiteralPath $base) { Remove-Item -LiteralPath $base -Recurse -Force -ErrorAction SilentlyContinue }
}
