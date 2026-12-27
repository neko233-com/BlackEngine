#requires -Version 7.7
# Container entry point. No host credentials, project mounts or external routing.
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
if (!$IsLinux -or (uname -m) -cne 'x86_64' -or $env:BE_CDN_KIRI -ne '1') {throw 'Run tools/test-kiri-cdn.ps1'}
$root=[IO.Path]::GetFullPath("$PSScriptRoot/../..")
$env:PATH="$root/bin:"+$env:PATH
$env:BLACKENGINE_RCLONE="$root/bin/rclone"
$env:RCLONE_CONFIG="$root/rclone.conf"
$test="$root/editor/tests"

function Start-ServiceProcess([string]$Program,[string[]]$Arguments) {
    $info=[Diagnostics.ProcessStartInfo]::new($Program)
    foreach ($arg in $Arguments) {$info.ArgumentList.Add($arg)}
    return [Diagnostics.Process]::Start($info)
}
function Stop-ServiceProcess($Process) {
    if (!$Process) {return}
    if (!$Process.HasExited) {$Process.Kill($true);$Process.WaitForExit()}
    $Process.Dispose()
}
$game="$root/game"
$origin="$root/origin"
$ab="$game/build/web.assetbundle"
foreach ($dir in "$game/build","$game/Editor/BuildConfigs","$origin/qa-bucket") {[void][IO.Directory]::CreateDirectory($dir)}
[IO.File]::WriteAllBytes($ab,[Security.Cryptography.RandomNumberGenerator]::GetBytes(65537))
$site=@{id='kiri';provider='aws';remote='loopback';bucket='qa-bucket';prefix='v1';baseUrl='https://example.invalid/v1';source='build/web.assetbundle'}
@{format='be.cdn/1';sites=@($site)} | ConvertTo-Json -Depth 5 | Set-Content "$game/Editor/cdn.json"
@{format='be.build-config/1';id='replay';scope='hot';first=@();hot=@(
    @{kind='existing';value='build/web.assetbundle'},@{kind='local';value=''},@{kind='cdn';value='kiri'}
)} | ConvertTo-Json -Depth 6 | Set-Content "$game/Editor/BuildConfigs/replay.json"
# Isolated S3-compatible server with no Internet or host port bindings.
$rsa=[Security.Cryptography.RSA]::Create(2048)
try {
    $req=[Security.Cryptography.X509Certificates.CertificateRequest]::new('CN=localhost',$rsa,'SHA256',[Security.Cryptography.RSASignaturePadding]::Pkcs1)
    $alt=[Security.Cryptography.X509Certificates.SubjectAlternativeNameBuilder]::new()
    $alt.AddIpAddress([Net.IPAddress]::Loopback)
    $req.CertificateExtensions.Add($alt.Build())
    $cert=$req.CreateSelfSigned([DateTimeOffset]::UtcNow.AddMinutes(-5),[DateTimeOffset]::UtcNow.AddHours(1))
    $env:RCLONE_CA_CERT="$root/loopback.crt"
    [IO.File]::WriteAllText($env:RCLONE_CA_CERT,$cert.ExportCertificatePem())
    [IO.File]::WriteAllText("$root/loopback.key",$rsa.ExportPkcs8PrivateKeyPem())
    $cert.Dispose()
} finally {$rsa.Dispose()}
@('[loopback]','type = s3','provider = AWS','endpoint = https://127.0.0.1:9081','region = us-east-1','force_path_style = true') |
    Set-Content $env:RCLONE_CONFIG
$s3=$http=$null
try {
    $s3=Start-ServiceProcess $env:BLACKENGINE_RCLONE @('serve','s3',$origin,'--cert',$env:RCLONE_CA_CERT,'--key',"$root/loopback.key",'--addr','127.0.0.1:9081')
    $http=Start-ServiceProcess "$root/bin/node" @("$root/tools/hot-server.mjs",'--project',$game,'--port','9082')
    Start-Sleep -Seconds 2
    if ($s3.HasExited -or $http.HasExited) {throw 'Local server startup failed'}
    $tool="$root/editor/tools/build-config.ps1"
    $review=& $tool -Action Plan -Name replay -Project $game | ConvertFrom-Json
    $publish=& $tool -Action Build -Name replay -Project $game -Expected $review.token | ConvertFrom-Json
    if ($publish.results.Count -ne 3) {throw 'Incomplete artifact, local, S3 pipeline'}
    Invoke-WebRequest -Uri http://127.0.0.1:9082/web.assetbundle -OutFile "$root/http.ab" -TimeoutSec 15
    & $env:BLACKENGINE_RCLONE copyto loopback:qa-bucket/v1/web.assetbundle "$root/s3.ab" --retries=1
    if ($LASTEXITCODE) {throw 'S3 read failed'}
    $digest=(Get-FileHash $ab).Hash
    if ((Get-FileHash "$root/s3.ab").Hash -cne $digest -or (Get-FileHash "$root/http.ab").Hash -cne $digest) {
        throw 'S3 / HTTP readback mismatch'
    }
    "PASS origin S3 HTTPS and HTTP loopback AB readback"
} finally {Stop-ServiceProcess $http;Stop-ServiceProcess $s3}

$env:RCLONE_CA_CERT=$null
& "$test/build-config.ps1"
& "$test/cdn-upload.ps1" -Rclone $env:BLACKENGINE_RCLONE
& "$test/cdn-sftp.ps1" -Rclone $env:BLACKENGINE_RCLONE
"BE_CDN_OK $digest"
