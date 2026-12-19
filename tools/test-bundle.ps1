#requires -Version 7.5
# Real HTTPS and HTTP, only loopback. Signing and server private keys live in memory.
using namespace System.Security.Cryptography
using namespace System.Security.Cryptography.X509Certificates
param([string]$Updater = "$PSScriptRoot/update-bundle.ps1", [switch]$Stress)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = [IO.Directory]::CreateDirectory("$PSScriptRoot/../build/bundle-tests").FullName
$tmp = [IO.Directory]::CreateDirectory("$root/$([guid]::NewGuid().ToString('N'))").FullName
$feed = [IO.Directory]::CreateDirectory("$tmp/feed").FullName
$cache = "$tmp/cache"
$active = "$cache/active.bepack"
$accepted = "$cache/bundle/accepted.be4"
$sign = [ECDsa]::Create([ECCurve+NamedCurves]::nistP256)
$caKey = $null
$serverKey = $null
$server = $anchor = $leaf = $null
function Server-Reply {
    $read = $server.StandardOutput.ReadLineAsync()
    if (!$read.Wait(5000) -or $read.Result -notmatch "\A[0-9]+\z") { throw "Local HTTPS test server timeout" }
    return [int]$read.Result
}
function Requests {
    $server.StandardInput.WriteLine("count")
    return Server-Reply
}

function Reject([scriptblock]$Action,[string]$Pattern) {
    try { & $Action } catch {
        if ($_.Exception.Message -match $Pattern) { return }

        $cause = $_.Exception.GetBaseException()
        Write-Warning $cause.Message
        throw
    }
    throw "Expected rejection: $Pattern"
}
function Expect([bool]$OK,[string]$Why) { if (!$OK) { throw $Why } }
function Test-ExplicitHTTP {
    $single="$PSScriptRoot/update-player.ps1"
    & "$PSScriptRoot/publish-player.ps1" -Signer $sign -Rgb '123456' -Version 1 -OutDir $feed
    $probe=[Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,0)
    $probe.Start()
    $port=$probe.LocalEndpoint.Port
    $probe.Stop()
    $pwshExe = if ($IsWindows) { Join-Path $PSHOME 'pwsh.exe' } else { [Environment]::ProcessPath }
    $start=[Diagnostics.ProcessStartInfo]::new($pwshExe)
    $start.UseShellExecute=$false
    $start.CreateNoWindow=$true
    $start.RedirectStandardOutput=$true
    foreach ($arg in '-NoProfile','-File',"$PSScriptRoot/serve-feed.ps1",'-Directory',$feed,'-Port',$port) {
        $start.ArgumentList.Add($arg)
    }
    $origin=[Diagnostics.Process]::Start($start)
    try {
        $url="http://127.0.0.1:$port/"
        $ready=$origin.StandardOutput.ReadLineAsync()
        Expect ($ready.Wait(8000) -and $ready.Result -eq "Feed ready: $url") 'HTTP test server startup'
        $options=@{UpdateUrl=$url;PublicKey="$tmp/key.der";Cache="$tmp/http"}
        foreach ($tool in $single,$Updater) {
            $warnings=@()
            & $tool @options -WarningVariable warnings
            Expect ($warnings.Count -eq 1 -and $warnings[0].Message -match 'unencrypted') 'Expected one HTTP warning'
        }
        Expect ([IO.File]::ReadAllText("$tmp/http/active.rgb.txt") -ceq '1193046') 'Incorrect HTTP color'
        Expect ([BitConverter]::ToInt32([IO.File]::ReadAllBytes("$tmp/http/active.bepack"),4) -eq 1) 'No HTTP bundle'
        # Deliberately negotiate TLS with the plaintext server. Falling back
        # to HTTP would find a fully valid signed release and wrongly succeed.
        $options.UpdateUrl="https://127.0.0.1:$port/"
        foreach ($tool in $single,$Updater) {
            Reject { & $tool @options } 'TLS|SSL|handshake|secure channel'
        }
        $options.UpdateUrl=$url
        $wrong=[ECDsa]::Create([ECCurve+NamedCurves]::nistP256)
        try { [IO.File]::WriteAllBytes("$tmp/wrong.der",$wrong.ExportSubjectPublicKeyInfo()) }
        finally { $wrong.Dispose() }
        $options.PublicKey="$tmp/wrong.der"
        $options.Cache="$tmp/untrusted"
        foreach ($tool in $single,$Updater) {
            Reject { & $tool @options -WarningAction SilentlyContinue } 'signature rejected'
        }
        Expect (![IO.File]::Exists("$tmp/untrusted/active.bepack") -and ![IO.File]::Exists("$tmp/untrusted/active.rgb.txt")) 'Untrusted HTTP content installed'
        'PASS HTTP: BE1 and BE4 signed GET, one warning each, no TLS downgrade, wrong key rejected'
    } finally {
        if (!$origin.HasExited) { $origin.Kill($true); $origin.WaitForExit() }
        $origin.Dispose()
    }
}
function Hash([byte[]]$Data) { [Convert]::ToHexStringLower([SHA256]::HashData($Data)) }
function Release([int]$Version,[string]$Rgb,[string]$Image,[int]$Rollout=10000) {
    & "$PSScriptRoot/publish-bundle.ps1" -Signer $sign -Mesh "$tmp/base.bemesh" -Texture $Image -Rgb $Rgb -Version $Version -Rollout $Rollout -OutDir $feed
}
function Write-TestIndex([int]$Version,[string]$Catalog) {
    $data = [Text.Encoding]::ASCII.GetBytes($Catalog)
    $id = Hash $data
    [IO.File]::WriteAllBytes("$feed/$id.becat",$data)
    $message = 'BE4:{0}:{1}' -f $Version,$id
    $sig = $sign.SignData([Text.Encoding]::ASCII.GetBytes($message),[HashAlgorithmName]::SHA256,[DSASignatureFormat]::IeeeP1363FixedFieldConcatenation)
    [IO.File]::WriteAllText("$feed/bundle.txt",$message + ':' + [Convert]::ToBase64String($sig))
}
function Check-Active([int]$Version,[string]$Rgb,[string]$Image,[string]$Sound) {
    $a = [IO.File]::ReadAllBytes($active)
    Expect ([Text.Encoding]::ASCII.GetString($a,0,4) -ceq 'BEP2' -and [BitConverter]::ToInt32($a,4) -eq $Version) 'Wrong active generation'
    $m = [BitConverter]::ToInt32($a,8)
    $t = [BitConverter]::ToInt32($a,12)
    $s = [BitConverter]::ToInt32($a,16)
    Expect ($a.Length -eq (56+$m+$t+$s) -and [Convert]::ToHexString($a,20,4) -ceq ($Rgb+'00')) 'Incorrect header/RGB'
    $sha = [SHA256]::Create()
    try {
        Expect ([Convert]::ToHexString($sha.ComputeHash($a,24,$m)) -eq (Get-FileHash "$tmp/base.bemesh").Hash) 'Wrong scene'
        Expect ([Convert]::ToHexString($sha.ComputeHash($a,24+$m,$t)) -eq (Get-FileHash $Image).Hash) 'Wrong texture'
        if ($Sound) {
            Expect ([Convert]::ToHexString($sha.ComputeHash($a,24+$m+$t,$s)) -eq (Get-FileHash $Sound).Hash) 'Wrong bank'
        } else { Expect ($s -eq 0) 'Unexpected audio override' }
        Expect ([Convert]::ToHexString($sha.ComputeHash($a,0,$a.Length-32)) -ceq [Convert]::ToHexString($a,$a.Length-32,32)) 'Wrong trailer'
    } finally { $sha.Dispose() }
}
try {
    $leafPem = ''; $keyB64 = ''
    $openssl = if ($IsWindows) { $null } else { Get-Command openssl -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1 }
    if ($openssl) {
        # .NET CertificateRequest.Create(ca, ...) blocks in the macOS sandbox keychain path.
        $caCnf="$tmp/ca.cnf"; $leafCnf="$tmp/leaf.cnf"; $caKeyPem="$tmp/ca-key.pem"; $caCertPem="$tmp/ca-cert.pem"
        $leafFile="$tmp/leaf.pem"; $keyDer="$tmp/server-key.der"; $csr="$tmp/server.csr"
        [IO.File]::WriteAllText($caCnf,"[req]`ndistinguished_name=dn`nx509_extensions=v3_ca`nprompt=no`n[dn]`nCN=BlackEngine local test root`n[v3_ca]`nbasicConstraints=critical,CA:TRUE`nkeyUsage=critical,keyCertSign`n")
        [IO.File]::WriteAllText($leafCnf,"subjectAltName=IP:127.0.0.1`nextendedKeyUsage=serverAuth`nbasicConstraints=CA:FALSE`n")
        $opensslSteps=@(
            @('req','-x509','-newkey','rsa:2048','-nodes','-keyout',$caKeyPem,'-out',$caCertPem,'-days','1','-config',$caCnf,'-sha256'),
            @('genpkey','-algorithm','RSA','-pkeyopt','rsa_keygen_bits:2048','-out',"$tmp/server-key.pem"),
            @('req','-new','-key',"$tmp/server-key.pem",'-out',$csr,'-subj','/CN=127.0.0.1'),
            @('x509','-req','-in',$csr,'-CA',$caCertPem,'-CAkey',$caKeyPem,'-CAcreateserial','-out',$leafFile,'-days','1','-sha256','-extfile',$leafCnf),
            @('x509','-in',$caCertPem,'-outform','DER','-out',"$tmp/ca.cer"),
            @('pkcs8','-topk8','-nocrypt','-in',"$tmp/server-key.pem",'-outform','DER','-out',$keyDer)
        )
        foreach ($step in $opensslSteps) {
            $global:LASTEXITCODE = 0
            $null = & $openssl.Source @step 2>&1
            if ($LASTEXITCODE -ne 0) { throw "openssl $($step[0]) failed (exit $LASTEXITCODE)" }
        }
        $leafPem = [IO.File]::ReadAllText($leafFile)
        $keyB64 = [Convert]::ToBase64String([IO.File]::ReadAllBytes($keyDer))
    } else {
        $now = [DateTimeOffset]::UtcNow
        $caKey = [RSA]::Create(2048)
        $serverKey = [RSA]::Create(2048)
        $ca = [CertificateRequest]::new('CN=BlackEngine local test root',$caKey,[HashAlgorithmName]::SHA256,[RSASignaturePadding]::Pkcs1)
        $ca.CertificateExtensions.Add([X509BasicConstraintsExtension]::new($true,$false,0,$true))
        $ca.CertificateExtensions.Add([X509KeyUsageExtension]::new([X509KeyUsageFlags]::KeyCertSign,$true))
        $anchor = $ca.CreateSelfSigned($now.AddMinutes(-5),$now.AddHours(1))
        [IO.File]::WriteAllBytes("$tmp/ca.cer",$anchor.RawData)
        $csr = [CertificateRequest]::new('CN=127.0.0.1',$serverKey,[HashAlgorithmName]::SHA256,[RSASignaturePadding]::Pkcs1)
        $names = [SubjectAlternativeNameBuilder]::new()
        $names.AddIpAddress([Net.IPAddress]::Loopback)
        $csr.CertificateExtensions.Add($names.Build())
        $csr.CertificateExtensions.Add([X509BasicConstraintsExtension]::new($false,$false,0,$true))
        $oids = [OidCollection]::new()
        [void]$oids.Add([Oid]::new('1.3.6.1.5.5.7.3.1'))
        $csr.CertificateExtensions.Add([X509EnhancedKeyUsageExtension]::new($oids,$false))
        $leaf = $csr.Create($anchor,$now.AddMinutes(-2),$now.AddMinutes(30),[RandomNumberGenerator]::GetBytes(16))
        $leafPem = $leaf.ExportCertificatePem()
        $keyB64 = [Convert]::ToBase64String($serverKey.ExportPkcs8PrivateKey())
    }
    $start = [Diagnostics.ProcessStartInfo]::new((Get-Command node -CommandType Application | Select-Object -First 1).Source)
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.RedirectStandardInput = $true
    $start.RedirectStandardOutput = $true
    $start.ArgumentList.Add("$PSScriptRoot/bundle-loopback.mjs")
    $start.ArgumentList.Add($feed)
    $server = [Diagnostics.Process]::Start($start)
    $server.StandardInput.WriteLine((@{
        leaf = $leafPem
        key = $keyB64
    } | ConvertTo-Json -Compress))
    [IO.File]::WriteAllBytes("$tmp/key.der",$sign.ExportSubjectPublicKeyInfo())
    $base = "https://127.0.0.1:$(Server-Reply)"
    $net = @{ UpdateUrl="$base/feed"; LoopbackCA="$tmp/ca.cer"; PublicKey="$tmp/key.der"; Cache=$cache }
    $local = @{ PublicKey="$tmp/key.der"; Cache=$cache }
    $small = "$tmp/checker.betex"
    $large = "$tmp/large.betex"
    & "$PSScriptRoot/cook-scene.ps1" -OutFile "$tmp/base.bemesh"
    & "$PSScriptRoot/cook-texture.ps1" -OutFile $small
    $pixels = [byte[]]::new(12+512*512*4)
    [Random]::new(137).NextBytes($pixels)
    [Text.Encoding]::ASCII.GetBytes('BTX1').CopyTo($pixels,0)
    [BitConverter]::GetBytes(512).CopyTo($pixels,4)
    [BitConverter]::GetBytes(512).CopyTo($pixels,8)
    [IO.File]::WriteAllBytes($large,$pixels)
    Release 1 AABBCC $small
    Reject { Release 1 AABBCC $small } 'increase'
    $other = [ECDsa]::Create([ECCurve+NamedCurves]::nistP256)
    try {
        Reject { & "$PSScriptRoot/publish-bundle.ps1" -Signer $other -Version 2 -Rgb AABBCC -Mesh "$tmp/base.bemesh" -Texture $small -OutDir $feed } 'key mismatch'
    } finally { $other.Dispose() }
    $original = [IO.File]::ReadAllText("$feed/bundle.txt")
    Test-ExplicitHTTP
    Reject { & $Updater @local -UpdateUrl 'ftp://127.0.0.1/feed' } 'HTTPS or explicit HTTP'
    Reject { & $Updater @local -UpdateUrl 'http://127.0.0.1/feed' -LoopbackCA "$tmp/ca.cer" } 'limited'
    Reject { & $Updater @local -UpdateUrl 'https://example.invalid/' -LoopbackCA "$tmp/ca.cer" } 'limited'
    Reject { & $Updater @local -UpdateUrl "$base/redirect" -LoopbackCA "$tmp/ca.cer" } '307'
    & $Updater @net
    Check-Active 1 AABBCC $small
    $bucket = [int][IO.File]::ReadAllText("$cache/bundle/bucket")
    Expect ($bucket -ge 0 -and $bucket -lt 10000) 'Invalid persistent bucket'
    $before = (Get-FileHash $accepted).Hash
    Release 2 11CCFF $large 100
    $current = [IO.File]::ReadAllText("$feed/bundle.txt")
    $catalog = [IO.File]::ReadAllText("$feed/$($current.Split(':')[2]).becat")
    $ids = $catalog.Split([char]10)[3].Split(':')[2].Split(',')
    $requestsBefore = (Requests)
    & $Updater @net -Bucket 100
    Expect (((Requests) - $requestsBefore) -eq 2) 'Ineligible bucket downloaded payload'
    Check-Active 1 AABBCC $small
    $last = "$feed/$($ids[-1]).bechunk"
    $tail = [IO.File]::ReadAllBytes($last)
    [IO.File]::Delete($last)
    Reject { & $Updater @net -Bucket 99 } '404'
    Expect ((Get-FileHash $accepted).Hash -ceq $before) 'Partial update committed'
    Check-Active 1 AABBCC $small
    # Offline restore must not evict the in-flight verified prefix.
    & $Updater @local -Offline
    [IO.File]::WriteAllBytes($last,[byte[]]::new($tail.Length))
    Reject { & $Updater @net -Bucket 99 } 'Invalid chunk'
    Check-Active 1 AABBCC $small
    [IO.File]::WriteAllBytes($last,$tail)
    for ($i=0;$i -lt 4;$i++) {
        $prefix = "$feed/$($ids[$i]).bechunk"
        Expect ([IO.File]::Exists("$cache/bundle/chunks/$($ids[$i]).bechunk")) 'Missing staged chunk'
        [IO.File]::Delete($prefix)
    }
    $requestsBefore = (Requests)
    $out = & $Updater @net -Bucket 99
    $out
    Expect ($out -match 'fetched=1 reused=6 bytes=12' -and ((Requests)-$requestsBefore) -eq 3) 'Resume downloaded the wrong objects'
    Check-Active 2 11CCFF $large
    $before = (Get-FileHash $accepted).Hash
    [IO.File]::WriteAllText("$feed/bundle.txt",$original)
    Reject { & $Updater @net } 'Stale'
    [IO.File]::WriteAllText("$feed/bundle.txt",$current.Replace('BE4:2:', 'BE4:3:'))
    Reject { & $Updater @net } 'signature'
    Write-TestIndex 2 ($catalog.Replace('BPK1:100','BPK1:9999'))
    Reject { & $Updater @net } 'conflicting'
    foreach ($bad in @($catalog.Replace('BE2:', 'BE1:'),$catalog.Replace('BE1:3:', 'BE1:03:'),
        $catalog.Replace($ids[0],'../bad'),$catalog.Replace('BPK1:100','BPK1:10001'),
        $catalog.Replace('BE3:1048588','BE3:16777229'),($catalog+[char]10))) {
        Write-TestIndex 3 $bad
        Reject { & $Updater @net } 'Invalid'
    }
    Expect ((Get-FileHash $accepted).Hash -ceq $before) 'Invalid catalog advanced signed floor'
    [IO.File]::WriteAllText("$feed/bundle.txt",$current)
    $corrupt = "$cache/bundle/chunks/$($ids[-1]).bechunk"
    [IO.File]::WriteAllBytes($corrupt,[byte[]]::new(12))
    Reject { & $Updater @local -Offline } 'offline asset'
    Check-Active 2 11CCFF $large
    & $Updater @net
    [IO.File]::Delete($active)
    & $Updater @local -Offline
    Check-Active 2 11CCFF $large
    Release 3 AABBCC $small
    & $Updater @net
    Check-Active 3 AABBCC $small
    $remaining = @(Get-ChildItem "$cache/bundle/chunks" -File)
    Expect ($remaining.Count -eq 3 -and ($remaining | Measure-Object Length -Sum).Sum -lt 64MB) 'Unreferenced chunks were not collected'
    Expect ($bucket -eq [int][IO.File]::ReadAllText("$cache/bundle/bucket")) 'Changed bucket'
    if ($Stress) {
        # Two distinct maximal textures nearly fill the live+candidate pin set.
        $max = [byte[]]::new(12 + 2048*2048*4)
        $rng = [Random]::new(820)
        foreach ($v in 4..6) {
            if ($v -eq 6) { [Array]::Clear($max) } else { $rng.NextBytes($max) }
            [Text.Encoding]::ASCII.GetBytes('BTX1').CopyTo($max,0)
            [BitConverter]::GetBytes(2048).CopyTo($max,4)
            [BitConverter]::GetBytes(2048).CopyTo($max,8)
            $image = "$tmp/tex-$v.betex"
            [IO.File]::WriteAllBytes($image,$max)
            Release $v 769AC5 $image
            if ($v -eq 5) {
                $last = "$feed/$(Hash ([byte[]]$max[-12..-1])).bechunk"
                [IO.File]::Delete($last)
                Reject { & $Updater @net } '404'
                Check-Active 4 769AC5 "$tmp/tex-4.betex"
                $pinned = (Get-ChildItem "$cache/bundle/chunks" -File | Measure-Object Length -Sum).Sum
                Expect ($pinned -gt 32MB -and $pinned -lt 64MB) 'Active or staging budget incorrect'
                [IO.File]::WriteAllBytes($last,[byte[]]$max[-12..-1])
            }
            $transfer = & $Updater @net
            $transfer
            Check-Active $v 769AC5 $image
            if ($v -eq 5) { Expect ($transfer -match 'fetched=1 reused=66 bytes=12') 'Max texture did not resume' }
            if ($v -eq 6) {
                $unique = @(Get-ChildItem "$cache/bundle/chunks" -File).Count
                Expect ($unique -eq 5 -and $transfer -match 'fetched=3 reused=64') 'Repeated hashes were not deduplicated'
            }
        }
        "PASS 2048x2048: interrupted pinnedBytes=$pinned/67108864, final uniqueChunks=$unique"
    }
    $bank = "$tmp/base.beaudio"
    & "$PSScriptRoot/cook-audio.ps1" -OutFile $bank
    & "$PSScriptRoot/publish-bundle.ps1" -Signer $sign -Mesh "$tmp/base.bemesh" -Texture $small -Audio $bank -Rgb CC4488 -Version 7 -OutDir $feed
    & $Updater @net
    Check-Active 7 CC4488 $small $bank
    $catId = [IO.File]::ReadAllText("$feed/bundle.txt").Split(':')[2]
    $list = [IO.File]::ReadAllText("$feed/$catId.becat")
    $broken = [IO.File]::ReadAllBytes($bank)
    $oldId = Hash $broken
    [Array]::Clear($broken,16,4)
    $badId = Hash $broken
    [IO.File]::WriteAllBytes("$feed/$badId.bechunk",$broken)
    $before = (Get-FileHash $accepted).Hash
    Write-TestIndex 8 ($list.Replace($oldId,$badId))
    Reject { & $Updater @net } 'Invalid audio clip'
    Expect ((Get-FileHash $accepted).Hash -ceq $before) 'Broken bank advanced signed floor'
    [IO.File]::Delete($active)
    & $Updater @local -Offline
    Check-Active 7 CC4488 $small $bank
    Release 9 AABBCC $small
    & $Updater @net
    Check-Active 9 AABBCC $small
    "PASS BE4: loopback TLS requests=$(Requests), rollout, resume, signed failures, cache repair, offline, republished rollback, pruning, atomic BE5 and reset"
} finally {
    if ($server) {
        $server.StandardInput.Close()
        if (!$server.WaitForExit(3000)) { $server.Kill(); $server.WaitForExit() }
        $server.Dispose()
    }
    foreach ($key in $leaf,$anchor,$serverKey,$caKey,$sign) { if ($key) { $key.Dispose() } }
    $item = Get-Item -LiteralPath $tmp
    if ($item.Parent.FullName -eq $root -and !$item.LinkType -and $item.Name -cmatch '^[a-f0-9]{32}$') {
        Remove-Item -LiteralPath $item.FullName -Force -Recurse
    }
}
