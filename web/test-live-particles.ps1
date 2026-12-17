#requires -Version 7.5
# Only temporary gameplay copies; no project keys, user browser profile or dist.
using namespace System.Security.Cryptography
param([switch]$BuildOnly)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
$out=(New-Item -ItemType Directory "$root/build/web/live-fx-$([guid]::NewGuid().ToString('N'))").FullName
Write-Host "Evidence: $out"
$listener=[Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,0)
$listener.Start()
try { $port=$listener.LocalEndpoint.Port } finally { $listener.Stop() }
$key=[ECDsa]::Create([ECCurve+NamedCurves]::nistP256)
$ascii=[Text.Encoding]::ASCII
function Build([string]$name) {
    $log="$dir/$name.log"
    & "$root/tools/player.ps1" web -Project $project -OutDir "$dir/$name" -Bundle `
        -PublicKey "$out/public.der" -UpdateUrl "http://127.0.0.1:$port/feed/" *> $log
    if ($LASTEXITCODE -or !(Test-Path -LiteralPath "$dir/$name/index.html")) { throw "Build failed: $log" }
}
function Publish([int]$version) {
    $fx | ConvertTo-Json | Set-Content -LiteralPath $asset -Encoding utf8NoBOM
    $game | ConvertTo-Json | Set-Content -LiteralPath $gamePath -Encoding utf8NoBOM
    & "$root/tools/publish-bundle.ps1" -Project $project @opts -Version $version -OutDir "$dir/v$version" *> "$dir/v$version.log"
}
function Bad([string]$name,[int]$field,[string]$value) {
    $target=(New-Item -ItemType Directory "$dir/$name").FullName
    $hash=(Get-Content -LiteralPath "$dir/v1/bundle.txt" -Raw).Split(':')[2]
    $text=[IO.File]::ReadAllText("$dir/v1/$hash.becat",$ascii)
    $header=$text.Split("`n")[0].Split(':')
    if ($header[0] -cne 'BPK4' -or $header.Length -ne 14) { throw 'Expected BPK4' }
    $header[$field]=$value
    $bytes=$ascii.GetBytes(($header -join ':')+$text.Substring($text.IndexOf("`n")))
    $hash=[Convert]::ToHexStringLower([SHA256]::HashData($bytes))
    [IO.File]::WriteAllBytes("$target/$hash.becat",$bytes)
    $message="BE4:99:$hash"
    $sig=$key.SignData($ascii.GetBytes("BEP1:${appId}:$message"),[HashAlgorithmName]::SHA256,
        [DSASignatureFormat]::IeeeP1363FixedFieldConcatenation)
    [IO.File]::WriteAllText("$target/bundle.txt",$message+':'+[Convert]::ToBase64String($sig),$ascii)
}
try {
    [IO.File]::WriteAllBytes("$out/public.der",$key.ExportSubjectPublicKeyInfo())
    foreach ($id in 'demo3d','demo2d') {
        $dir=(New-Item -ItemType Directory "$out/$id").FullName
        $project="$dir/project"
        Write-Host "Preparing $id"
        $null=& "$root/tools/templates.ps1" -Action Create -Id $id -ScenePreset gameplay -Project $project
        $appId=(& "$root/tools/player-identity.ps1" -Project $project -RequireGraph).applicationId
        $gamePath="$project/game.settings.json"
        $game=Get-Content -LiteralPath $gamePath -Raw | ConvertFrom-Json
        $game.speed=1
        $game.palette=0
        $asset="$project/assets/particles.json"
        $opts=@{Signer=$key;CookCache="$dir/cache"}
        $fx=[ordered]@{format='blackengine.particles/1';enabled=$true;canvas=($id -eq 'demo2d')
            seed=233;count=48;life=48;interval=24;x=0;y=1000;z=0;rgb='FFB84D'}
        Publish 1
        Bad noncanonical 10 '-0'
        if ($id -eq 'demo2d') { Bad world 5 '0' }
        Build site
        $game.speed=2
        Publish 2
        $fx.seed=234;$fx.canvas=$true;$fx.rgb='12AAEF';$fx.count=7;$fx.y=0
        Publish 3
        $game.palette=1
        Publish 4
        $fx.enabled=$false
        Publish 5
        & "$root/tools/publish-bundle.ps1" -Graph "$project/assets/game.graph.json" -ApplicationId $appId @opts `
            -GameSpeed 1 -Version 6 -OutDir "$dir/v6" *> "$dir/v6.log"
        if ($id -eq 'demo3d') { Build stripped }
    }
} finally { $key.Dispose() }
Write-Host "Replay: node web/verify-live-particles.mjs $out"
if (!$BuildOnly) {
    & node "$PSScriptRoot/verify-live-particles.mjs" $out
    if ($LASTEXITCODE) {throw "WebGPU live particle test failed: $out"}
}
