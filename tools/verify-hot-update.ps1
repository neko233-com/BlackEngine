#requires -Version 7.5
<#
.SYNOPSIS
    One-command local verification for BlackEngine signed game hot-updates.

.DESCRIPTION
    Runs a real end-to-end loop without any external service or private key on disk:
      1. native runtime hot-reload tests (tests/hot_reload.test.wang --native)
      2. project round-trip: publish-bundle -Project -> local HTTPS serve-feed ->
         update-bundle (fresh cache) -> tampered bundle rejected -> v2 upgrade ->
         offline rebuild -> cross-project applicationId rejected
      3. tools/test-bundle.ps1 (signed BE4 feed, rollout, resume, GC, HTTPS/HTTP)
      4. tools/test-project-signatures.ps1 (BEP1 domains, 95 rejection matrix)
      5. optional -IncludeLive: live game settings / live particle settings suites
    6. optional -IncludeSchema: code-reload schema guards (layout-hash rejection, fw boundary)

    All child processes are hidden (no console window). Loopback only: 127.0.0.1.
    Report JSON is written to <OutDir>/hot-verify-report.json; raw server stdout/stderr
    stay in the per-run work folder when -KeepWork is set.

.PARAMETER OutDir
    Report and work parent folder. Default build/hot-verify under the engine root.

.PARAMETER Project
    Optional existing project to test instead of creating a fresh demo2d template.

.PARAMETER SkipRuntimeTests / -SkipBundleSuite / -SkipSignatureSuite
    Skip the named phase (useful while iterating on one layer).

.PARAMETER IncludeLive
    Also run test-live-game-settings.ps1 and test-particle-settings.ps1.

.PARAMETER IncludeSchema
    Also run test-reload-schema.ps1: layout/import/class fingerprint rejection
    and the installed framework (fw) boundary guards for the code-reload lane.

.PARAMETER KeepWork
    Keep the temporary work folder (feed, CA, caches) even on success.
#>
using namespace System.Security.Cryptography
using namespace System.Security.Cryptography.X509Certificates
param(
    [string]$OutDir = "$PSScriptRoot/../build/hot-verify",
    [string]$Project = '',
    [switch]$SkipRuntimeTests,
    [switch]$SkipBundleSuite,
    [switch]$SkipSignatureSuite,
    [switch]$IncludeLive,
    [switch]$IncludeSchema,
    [switch]$KeepWork
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$engineRoot = Split-Path -Parent $PSScriptRoot
if (![IO.Path]::IsPathRooted($OutDir)) { $OutDir = Join-Path $engineRoot $OutDir }
$outDir = [IO.Directory]::CreateDirectory($OutDir).FullName
$runId = [guid]::NewGuid().ToString('N').Substring(0, 8)
$work = [IO.Directory]::CreateDirectory((Join-Path $outDir "work-$runId")).FullName

$script:steps = [System.Collections.Generic.List[object]]::new()
$script:rejections = 0
$script:failed = $false
$script:server = $null
$suiteStart = [DateTimeOffset]::UtcNow

function Add-Step([string]$Name, [string]$Status, [double]$Seconds, [string]$Detail) {
    $entry = [ordered]@{
        name = $Name
        status = $Status
        durationSec = [math]::Round($Seconds, 2)
        detail = $Detail
    }
    $script:steps.Add($entry)
    $tag = if ($Status -eq 'passed') { 'PASS' } else { 'FAIL' }
    Write-Host ("[hot] {0} {1} ({2}s) {3}" -f $tag, $Name, $entry.durationSec, $Detail)
}

function Run-Step([string]$Name, [scriptblock]$Body) {
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    try {
        $detail = & $Body
        if ($detail -isnot [string]) { $detail = [string]$detail }
        $lines = @($detail -split "`r?`n" | Where-Object { $_.Trim() -ne '' })
        $summary = if ($lines.Count -gt 0) { $lines[-1].Trim() } else { 'ok' }
        if ($summary.Length -gt 180) { $summary = $summary.Substring(0, 180) }
        $sw.Stop()
        Add-Step $Name 'passed' $sw.Elapsed.TotalSeconds $summary
        return $summary
    } catch {
        $sw.Stop()
        $msg = $_.Exception.Message -replace "`r?`n", ' '
        if ($msg.Length -gt 300) { $msg = $msg.Substring(0, 300) }
        Add-Step $Name 'failed' $sw.Elapsed.TotalSeconds $msg
        throw
    }
}

function Run-Script([string]$Path, [hashtable]$Params = @{}, [switch]$AllowExit) {
    $global:LASTEXITCODE = 0
    $out = & $Path @Params 2>&1 | Out-String
    $code = $LASTEXITCODE
    if (!$AllowExit -and $code -ne 0) {
        $tail = @($out -split "`r?`n" | Where-Object { $_.Trim() -ne '' } | Select-Object -Last 3) -join ' | '
        if ($tail.Length -gt 240) { $tail = $tail.Substring($tail.Length - 240) }
        throw "$(Split-Path -Leaf $Path) exited $code`: $tail"
    }
    return $out
}

function ConvertTo-Pem([byte[]]$Der, [string]$Label) {
    $b64 = [Convert]::ToBase64String($Der)
    $chunks = for ($i = 0; $i -lt $b64.Length; $i += 64) { $b64.Substring($i, [Math]::Min(64, $b64.Length - $i)) }
    return "-----BEGIN $Label-----`n" + ($chunks -join "`n") + "`n-----END $Label-----`n"
}

function New-LoopbackFeedCert([string]$Directory) {
    $caCer = Join-Path $Directory 'ca.cer'
    $leafPem = Join-Path $Directory 'server-cert.pem'
    $keyPem = Join-Path $Directory 'server-key.pem'
    $openssl = Get-Command openssl -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($openssl -and !$IsWindows) {
        # .NET CertificateRequest.Create(ca, ...) hangs inside the macOS sandbox
        # keychain path; OpenSSL/LibreSSL is the supported non-Windows generator.
        $caCnf = Join-Path $Directory 'ca.cnf'
        $leafCnf = Join-Path $Directory 'leaf.cnf'
        $csr = Join-Path $Directory 'server.csr'
        [IO.File]::WriteAllText($caCnf, "[req]`ndistinguished_name=dn`nx509_extensions=v3_ca`nprompt=no`n[dn]`nCN=BlackEngine hot-verify local root`n[v3_ca]`nbasicConstraints=critical,CA:TRUE`nkeyUsage=critical,keyCertSign`n")
        [IO.File]::WriteAllText($leafCnf, "subjectAltName=IP:127.0.0.1`nextendedKeyUsage=serverAuth`nbasicConstraints=CA:FALSE`n")
        $caKeyPem = Join-Path $Directory 'ca-key.pem'
        $caCertPem = Join-Path $Directory 'ca-cert.pem'
        $steps = @(
            @('req', '-x509', '-newkey', 'rsa:2048', '-nodes', '-keyout', $caKeyPem, '-out', $caCertPem, '-days', '1', '-config', $caCnf, '-sha256'),
            @('genpkey', '-algorithm', 'RSA', '-pkeyopt', 'rsa_keygen_bits:2048', '-out', $keyPem),
            @('req', '-new', '-key', $keyPem, '-out', $csr, '-subj', '/CN=127.0.0.1'),
            @('x509', '-req', '-in', $csr, '-CA', $caCertPem, '-CAkey', $caKeyPem, '-CAcreateserial', '-out', $leafPem, '-days', '1', '-sha256', '-extfile', $leafCnf),
            @('x509', '-in', $caCertPem, '-outform', 'DER', '-out', $caCer)
        )
        foreach ($step in $steps) {
            $global:LASTEXITCODE = 0
            $null = & $openssl.Source @step 2>&1
            if ($LASTEXITCODE -ne 0) { throw "openssl $($step[0]) failed (exit $LASTEXITCODE)" }
        }
        return @{ CaCer = $caCer; LeafPem = $leafPem; KeyPem = $keyPem }
    }
    $now = [DateTimeOffset]::UtcNow
    $serverKey = [RSA]::Create(2048)
    $caKey = [RSA]::Create(2048)
    try {
        $caReq = [CertificateRequest]::new('CN=BlackEngine hot-verify local root', $caKey, [HashAlgorithmName]::SHA256, [RSASignaturePadding]::Pkcs1)
        $caReq.CertificateExtensions.Add([X509BasicConstraintsExtension]::new($true, $false, 0, $true))
        $caReq.CertificateExtensions.Add([X509KeyUsageExtension]::new([X509KeyUsageFlags]::KeyCertSign, $true))
        $ca = $caReq.CreateSelfSigned($now.AddMinutes(-5), $now.AddHours(1))
        [IO.File]::WriteAllBytes($caCer, $ca.RawData)

        $leafReq = [CertificateRequest]::new('CN=127.0.0.1', $serverKey, [HashAlgorithmName]::SHA256, [RSASignaturePadding]::Pkcs1)
        $san = [SubjectAlternativeNameBuilder]::new()
        $san.AddIpAddress([Net.IPAddress]::Loopback)
        $leafReq.CertificateExtensions.Add($san.Build())
        $leafReq.CertificateExtensions.Add([X509BasicConstraintsExtension]::new($false, $false, 0, $true))
        $oids = [OidCollection]::new()
        [void]$oids.Add([Oid]::new('1.3.6.1.5.5.7.3.1'))
        $leafReq.CertificateExtensions.Add([X509EnhancedKeyUsageExtension]::new($oids, $false))
        $leaf = $leafReq.Create($ca, $now.AddMinutes(-2), $now.AddMinutes(30), [RandomNumberGenerator]::GetBytes(16))

        [IO.File]::WriteAllText($leafPem, $leaf.ExportCertificatePem())
        [IO.File]::WriteAllText($keyPem, $serverKey.ExportPkcs8PrivateKeyPem())
        return @{ CaCer = $caCer; LeafPem = $leafPem; KeyPem = $keyPem }
    } finally { $caKey.Dispose(); $serverKey.Dispose() }
}

function Get-FreeLoopbackPort {
    $listener = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, 0)
    $listener.Start()
    try { return $listener.LocalEndpoint.Port } finally { $listener.Stop() }
}

try {
    Write-Host "[hot] work=$work"

    # 1) native runtime hot-reload tests
    if (!$SkipRuntimeTests) {
        Run-Step 'runtime-hot-reload-tests' {
            . "$PSScriptRoot/wang.ps1"
            $wang = Get-Wang
            $files = @('tests/HotReload.test.wang', 'tests/EditorHotReload.test.wang', 'tests/WanglibRuntime.test.wang', 'tests/hot_reload.test.wang') |
                ForEach-Object { Join-Path $engineRoot $_ } | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -Unique
            if (!$files) { throw 'HotReload test file not found under tests/' }
            $summary = @()
            foreach ($testFile in $files) {
                $global:LASTEXITCODE = 0
                $out = & $wang test $testFile -j 1 --native 2>&1 | Out-String
                if ($LASTEXITCODE -ne 0) { throw "wang test $(Split-Path -Leaf $testFile) exited $LASTEXITCODE" }
                $line = @($out -split "`r?`n" | Where-Object { $_ -match '\d+ passed' -and $_ -match '0 failed' } | Select-Object -Last 1)
                if ($line.Count -eq 0) { throw "unexpected wang test result: $($out.Trim())" }
                $summary += (Split-Path -Leaf $testFile) + ': ' + $line[0].Trim()
            }
            return ($summary -join '; ')
        }
    }

    # 2) project publish -> HTTPS feed -> install -> tamper reject -> upgrade -> offline -> wrong domain
    Run-Step 'project-hot-update-roundtrip' {
        $tplRoot = [IO.Directory]::CreateDirectory((Join-Path $work 'templates')).FullName
        if ($Project) {
            $projectPath = (Get-Item -LiteralPath $Project).FullName
            if (!(Test-Path -LiteralPath (Join-Path $projectPath 'blackengine.project.json'))) {
                throw "-Project has no blackengine.project.json: $projectPath"
            }
        } else {
            $projectPath = Join-Path $tplRoot 'game'
            $null = Run-Script "$PSScriptRoot/templates.ps1" @{ Action = 'Create'; Project = $projectPath; Id = 'demo3d'; ScenePreset = 'gameplay'; ApplicationId = 'com.neko233.blackengine.hotverify3d' }
        }
        $identity = & "$PSScriptRoot/player-identity.ps1" -Project $projectPath
        $appId = [string]$identity.applicationId
        if (!$appId) { throw 'player-identity returned no applicationId' }
        $projInfo = Get-Content -Raw -LiteralPath (Join-Path $projectPath 'blackengine.project.json') | ConvertFrom-Json -AsHashtable
        $is2d = ($projInfo['template'] -ceq 'demo2d')
        $hasParticles = $false
        if (Test-Path -LiteralPath (Join-Path $projectPath 'assets/particles.json')) {
            $fx = & "$PSScriptRoot/read-particle-settings.ps1" -Project $projectPath -Sprites:$is2d
            if ($fx -is [System.Collections.IDictionary] -and $fx.Contains('enabled')) { $hasParticles = [bool]$fx['enabled'] }
            elseif ($null -ne $fx -and $fx.PSObject.Properties['enabled']) { $hasParticles = [bool]$fx.enabled }
        }
        Write-Host "[hot]   project=$projectPath applicationId=$appId sprites=$is2d particles=$hasParticles"

        $signer = [ECDsa]::Create([ECCurve+NamedCurves]::nistP256)
        $publicDer = Join-Path $work 'public.der'
        [IO.File]::WriteAllBytes($publicDer, $signer.ExportSubjectPublicKeyInfo())
        $feed = [IO.Directory]::CreateDirectory((Join-Path $work 'feed')).FullName
        $cookCache = [IO.Directory]::CreateDirectory((Join-Path $work 'cook')).FullName

        $publish = {
            param([int]$Ver)
            $null = Run-Script "$PSScriptRoot/publish-bundle.ps1" @{
                Project = $projectPath; Signer = $signer; Version = $Ver; OutDir = $feed; CookCache = $cookCache
            }
            if (!(Test-Path -LiteralPath (Join-Path $feed 'bundle.txt'))) { throw "publish v$Ver did not write bundle.txt" }
        }
        & $publish 1
        $bundleEntries = @(Get-ChildItem -LiteralPath $feed -File).Count
        if ($bundleEntries -lt 2) { throw "feed has only $bundleEntries object(s) after publish" }

        $certs = New-LoopbackFeedCert $work
        $port = Get-FreeLoopbackPort
        $node = (Get-Command node -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
        $psi = [System.Diagnostics.ProcessStartInfo]::new($node)
        $psi.UseShellExecute = $false
        $psi.CreateNoWindow = $true
        $psi.RedirectStandardOutput = $true
        $psi.RedirectStandardError = $true
        foreach ($arg in "$PSScriptRoot/serve-feed.mjs", $feed, "$port", "$PID", $certs.LeafPem, $certs.KeyPem) { $psi.ArgumentList.Add($arg) }
        $script:server = [System.Diagnostics.Process]::Start($psi)
        $ready = $script:server.StandardOutput.ReadLineAsync()
        if (!$ready.Wait(10000)) { throw 'local HTTPS feed server did not become ready within 10s' }
        $expectedReady = "Feed ready: https://127.0.0.1:$port/"
        if ($ready.Result -ne $expectedReady) { throw "unexpected feed readiness line: $($ready.Result)" }
        # Drain the rest of the server output asynchronously so downloads cannot block on a full pipe.
        $stdoutTask = $script:server.StandardOutput.ReadToEndAsync()
        $stderrTask = $script:server.StandardError.ReadToEndAsync()
        $url = "https://127.0.0.1:$port/"

        $clientFor = {
            param([string]$CacheDir, [string]$Id)
            $h = @{ PublicKey = $publicDer; Cache = $CacheDir; ApplicationId = $Id; Sprites = $is2d }
            if ($hasParticles) { $h.Particles = $true }
            return $h
        }
        $trial1 = Join-Path $work 'trial-v1'
        $c1 = & $clientFor $trial1 $appId
        $instOut = Run-Script "$PSScriptRoot/update-bundle.ps1" ($c1 + @{ UpdateUrl = $url; LoopbackCA = $certs.CaCer })
        $installedFiles = @(Get-ChildItem -LiteralPath $trial1 -Recurse -File -ErrorAction SilentlyContinue)
        if ($installedFiles.Count -lt 1) { throw 'HTTPS update reported success but cache is empty' }
        Write-Host "[hot]   https install files=$($installedFiles.Count) first=$($installedFiles[0].Name)"

        # Tampered manifest must be rejected and must not advance the target cache.
        $bundleFile = Join-Path $feed 'bundle.txt'
        $originalBundle = [IO.File]::ReadAllBytes($bundleFile)
        $tampered = [byte[]]$originalBundle.Clone()
        $last = $tampered.Length - 1
        $tampered[$last] = if ($tampered[$last] -eq [byte][char]'A') { [byte][char]'B' } else { [byte][char]'A' }
        [IO.File]::WriteAllBytes($bundleFile, $tampered)
        try {
            $tamperCache = Join-Path $work 'trial-tamper'
            $ct = & $clientFor $tamperCache $appId
            $rejected = $false
            try {
                $null = & "$PSScriptRoot/update-bundle.ps1" @ct -UpdateUrl $url -LoopbackCA $certs.CaCer 2>&1
            } catch { $rejected = $true }
            if (!$rejected) { throw 'tampered bundle.txt was accepted' }
            $script:rejections++
            $tamperFiles = @(Get-ChildItem -LiteralPath $tamperCache -Recurse -File -ErrorAction SilentlyContinue)
            if ($tamperFiles.Count -gt 0) { Write-Host "[hot]   tamper cache files=$($tamperFiles.Count) (staging only expected)" }
        } finally {
            [IO.File]::WriteAllBytes($bundleFile, $originalBundle)
        }

        # v2 upgrade on the already installed cache
        & $publish 2
        $upgOut = Run-Script "$PSScriptRoot/update-bundle.ps1" ($c1 + @{ UpdateUrl = $url; LoopbackCA = $certs.CaCer })
        Write-Host "[hot]   upgrade v2 ok"

        # Offline rebuild from cache (remove derived active files first if present)
        $derived = @(Get-ChildItem -LiteralPath $trial1 -Recurse -File | Where-Object { $_.Name -like 'active.*' -or $_.Name -eq 'current.txt' })
        foreach ($f in $derived) { Remove-Item -LiteralPath $f.FullName -Force }
        $null = Run-Script "$PSScriptRoot/update-bundle.ps1" ($c1 + @{ Offline = $true })

        # Wrong project identity must be rejected with no installed files
        $wrongCache = Join-Path $work 'trial-wrong-id'
        $cw = & $clientFor $wrongCache 'org.example.other'
        $wrongRejected = $false
        try {
            $null = & "$PSScriptRoot/update-bundle.ps1" @cw -UpdateUrl $url -LoopbackCA $certs.CaCer 2>&1
        } catch { $wrongRejected = $true }
        if (!$wrongRejected) { throw 'cross-project applicationId update was accepted' }
        $script:rejections++
        $wrongFiles = @(Get-ChildItem -LiteralPath $wrongCache -Recurse -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -notin '.update.lock', 'bucket' })
        if ($wrongFiles.Count -gt 0) { throw "wrong-applicationId update left $($wrongFiles.Count) payload file(s)" }

        return "published+installed+upgraded+offline; objects=$bundleEntries; rejections=2"
    }

    # 3) existing signed bundle suite (BE4, rollout, resume, GC, HTTPS/HTTP)
    if (!$SkipBundleSuite) {
        Run-Step 'bundle-feed-suite' {
            $out = Run-Script "$PSScriptRoot/test-bundle.ps1"
            $line = @($out -split "`r?`n" | Where-Object { $_.Trim() -ne '' } | Select-Object -Last 1)
            if ($line.Count -gt 0) { return $line[0] } else { return 'passed' }
        }
    }

    # 4) BEP1 signature-domain rejection matrix
    if (!$SkipSignatureSuite) {
        Run-Step 'project-signature-domain-suite' {
            $out = Run-Script "$PSScriptRoot/test-project-signatures.ps1"
            $line = @($out -split "`r?`n" | Where-Object { $_.Trim() -ne '' } | Select-Object -Last 1)
            if ($line.Count -gt 0) { return $line[0] } else { return 'passed' }
        }
    }

    # 5) optional live settings suites
    if ($IncludeLive) {
        Run-Step 'live-game-settings' { Run-Script "$PSScriptRoot/test-live-game-settings.ps1" | Out-Null; 'passed' }
        Run-Step 'live-particle-settings' { Run-Script "$PSScriptRoot/test-particle-settings.ps1" | Out-Null; 'passed' }
    }

    # 6) optional code-reload schema guard (layout/import/class fingerprint rejection, fw boundary)
    if ($IncludeSchema) {
        Run-Step 'reload-schema-guards' { Run-Script "$PSScriptRoot/test-reload-schema.ps1" | Out-Null; 'passed' }
    }
} catch {
    $script:failed = $true
    Write-Host "[hot] FAILED: $($_.Exception.Message)"
} finally {
    if ($null -ne $script:server) {
        try { if (!$script:server.HasExited) { $script:server.Kill($true) } } catch { }
        try { $script:server.Dispose() } catch { }
    }
}

$finished = [DateTimeOffset]::UtcNow
$report = [ordered]@{
    schema = 1
    tool = 'tools/verify-hot-update.ps1'
    status = if ($script:failed) { 'failed' } else { 'passed' }
    startedAt = $suiteStart.ToString('o')
    finishedAt = $finished.ToString('o')
    durationSec = [math]::Round(($finished - $suiteStart).TotalSeconds, 2)
    platform = if ($IsWindows) { 'windows' } elseif ($IsMacOS) { 'macos' } elseif ($IsLinux) { 'linux' } else { 'unknown' }
    pwsh = $PSVersionTable.PSVersion.ToString()
    work = $work
    rejections = $script:rejections
    steps = @($script:steps)
}
$reportPath = Join-Path $outDir 'hot-verify-report.json'
Set-Content -LiteralPath $reportPath -Value ($report | ConvertTo-Json -Depth 6) -Encoding utf8NoBOM
if (!$KeepWork -and !$script:failed) {
    try { Remove-Item -LiteralPath $work -Recurse -Force } catch { }
} else {
    Write-Host "[hot] work kept: $work"
}
Write-Host ("[hot] {0} steps={1} rejections={2} duration={3}s report={4}" -f $report.status, $script:steps.Count, $script:rejections, $report.durationSec, $reportPath)
if ($script:failed) { exit 1 }
exit 0