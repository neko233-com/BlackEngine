#requires -Version 7.5
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/build-tooling/transport.ps1"
foreach ($bad in 'file:///C:/feed','ftp://example.com','http://','http://a.b:0','//example.com',
    'http://u:p@example.com','https://example.com/path?host=other','http://example.com#host',
    'http://*.example.com','https://example.com/host\file','https://@example.com','http://example.com.',
    'https://host:80000','http://bad domain','https://example.com/%00?query') {
    $rejected = $false
    try { $null = Resolve-AndroidFeed $bad } catch { $rejected = $true }
    if (!$rejected) { throw "Accepted invalid endpoint: $bad" }
}
foreach ($hostName in '127.0.0.1','localhost','feed.example.com','[::1]','xn--fsqu00a.xn--0zwm56d') {
    $url = "$($hostName):8023/assets"
    $safe = Resolve-AndroidFeed "https://$url/"
    $opt = Resolve-AndroidFeed "http://$url/"
    if ($safe.Policy -or $safe.Address -cne "https://$url" -or $opt.Address -cne "http://$url") { throw 'Protocol or URL changed' }
    $policy = ([xml]$opt.Policy).'network-security-config'
    $domain = $policy.'domain-config'.domain
    if ($policy.'base-config'.cleartextTrafficPermitted -cne 'false' -or
        $policy.'domain-config'.cleartextTrafficPermitted -cne 'true' -or
        $domain.includeSubdomains -cne 'false' -or $domain.InnerText -cne $hostName -or
        $policy.SelectNodes('//domain').Count -ne 1 -or $policy.SelectNodes('//trust-anchors').Count) {
        throw "Unexpected Android permission scope for $hostName"
    }
}
$rejected = $false
try { & "$PSScriptRoot/../pack-apk.wang.ps1" -UpdateUrl 'http://127.0.0.1:8765' } catch {
    if ($_.Exception.Message -notlike '*-PublicKey*') { throw }
    $rejected = $true
}
if (!$rejected) { throw 'Accepted missing HTTP public key' }
'Android HTTP(S) origin policy and missing signing key passed'
