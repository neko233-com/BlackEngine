#requires -Version 7.7
# Loopback-only SFTP server. Temporary identities are removed with the fixture.
param([Parameter(Mandatory)][string]$Rclone)
$ErrorActionPreference='Stop'
$tool="$PSScriptRoot/../tools/cdn-upload.ps1"
$dir=[IO.Directory]::CreateDirectory("$PSScriptRoot/../build/sftp-$([guid]::NewGuid())").FullName
$project="$dir/game"
$server=$null
# The minimal Kiri runtime has no OpenSSH tools. Generate disposable SSH
# fixtures in the container and encode just the public RSA fields for rclone.
function New-TestIdentity([string]$File) {
    $rsa=[Security.Cryptography.RSA]::Create(2048)
    try {
        [IO.File]::WriteAllText($File,$rsa.ExportRSAPrivateKeyPem())
        $key=$rsa.ExportParameters($false)
        $wire=[IO.MemoryStream]::new()
        foreach ($part in [Text.Encoding]::ASCII.GetBytes('ssh-rsa'),$key.Exponent,([byte[]](@(0)+$key.Modulus))) {
            $wire.Write([BitConverter]::GetBytes([Net.IPAddress]::HostToNetworkOrder([int]$part.Length)))
            $wire.Write($part)
        }
        [IO.File]::WriteAllText("$File.pub","ssh-rsa "+[Convert]::ToBase64String($wire.ToArray()))
    } finally {$rsa.Dispose()}
}
$prior=@{}
foreach ($k in 'BLACKENGINE_CDN_MACHINES','BLACKENGINE_CDN_PASSWORD_LOOPBACK','BLACKENGINE_RCLONE','RCLONE_CONFIG') {
    $prior[$k]=[Environment]::GetEnvironmentVariable($k)
}
try {
    $env:BLACKENGINE_RCLONE=(Get-Item -LiteralPath $Rclone).FullName
    $env:BLACKENGINE_CDN_MACHINES=$dir
    $env:RCLONE_CONFIG="$dir/rclone.conf"
    [IO.File]::WriteAllText($env:RCLONE_CONFIG,'')
    foreach ($path in "$project/Editor","$project/build","$dir/origin") {[void][IO.Directory]::CreateDirectory($path)}
    foreach ($name in 'host','identity') {
        New-TestIdentity "$dir/$name"
    }
    $listener=[Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,0)
    $listener.Start();$port=$listener.LocalEndpoint.Port;$listener.Stop()
    $addr="127.0.0.1:$port"
    "[127.0.0.1]:$port $(Get-Content "$dir/host.pub")" | Set-Content "$dir/known_hosts"
    $info=[Diagnostics.ProcessStartInfo]::new($env:BLACKENGINE_RCLONE)
    foreach ($arg in 'serve','sftp',"$dir/origin",'--key',"$dir/host",'--addr',$addr,'--user','fixture','--authorized-keys',"$dir/identity.pub") {
        $info.ArgumentList.Add($arg)
    }
    $info.Environment['RCLONE_PASS']=[guid]::NewGuid().ToString('N')
    $server=[Diagnostics.Process]::Start($info)
    Start-Sleep -Milliseconds 1200
    if ($server.HasExited) {throw 'SFTP fixture exited'}
    @{host='127.0.0.1';port="$port";user='fixture';root='/';knownHosts="$dir/known_hosts";keyFile="$dir/identity"} |
        ConvertTo-Json | Set-Content "$dir/loopback.json"
    $site=@{id='qa';provider='ssh';remote='loopback';bucket='qa-objects';prefix='assets';baseUrl='https://test.example.com/';source='build/test.ab'}
    foreach ($method in 'password','key','password,key','key,password') {
        $site.auth=$method
        $env:BLACKENGINE_CDN_PASSWORD_LOOPBACK=if ($method -eq 'password,key') {'expired-fixture'} else {$info.Environment['RCLONE_PASS']}
        if ($method -eq 'key,password') {
            # A machine without a configured key can use its password instead.
            @{host='127.0.0.1';port="$port";user='fixture';root='/';knownHosts="$dir/known_hosts"} |
                ConvertTo-Json | Set-Content "$dir/loopback.json"
        }
        @{format='be.cdn/1';sites=@($site)} | ConvertTo-Json -Depth 5 | Set-Content "$project/Editor/cdn.json"
        [IO.File]::WriteAllText("$project/build/test.ab",$method)
        $review=& $tool -Project $project -Site qa -Action Plan | ConvertFrom-Json
        $null=& $tool -Project $project -Site qa -Action Upload -Expected $review.token
        if ([IO.File]::ReadAllText("$dir/origin/qa-objects/assets/test.ab") -cne $method) {throw 'SFTP bytes changed'}
        "PASS SFTP $method"
    }
} finally {
    if ($server) {
        if (!$server.HasExited) {$server.Kill($true);$server.WaitForExit()}
        $server.Dispose()
    }
    foreach ($k in $prior.Keys) {[Environment]::SetEnvironmentVariable($k,$prior[$k])}
    [IO.Directory]::Delete($dir,$true)
}
