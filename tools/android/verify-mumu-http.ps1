#requires -Version 7.5
# Exercises the standard, signed network app, NOT the development file feed.
param(
    [switch]$RejectUntrustedTls,
    [string]$Project = "$PSScriptRoot/../../build/garden-v2",
    [string]$Manager = 'C:\IDE\Netease\MuMu\nx_main\MuMuManager.exe',
    [ValidateRange(0,999)][int]$Instance = 0,
    [string]$Adb = 'adb.exe'
)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path "$PSScriptRoot/../..").Path
$info = (& $Manager info -v $Instance | Out-String) | ConvertFrom-Json
if ($LASTEXITCODE -or $info.index -ne $Instance -or !$info.is_android_started -or
    $info.adb_host_ip -ne '127.0.0.1' -or !$info.adb_port) { throw 'Start the selected MuMu instance first' }
$serial = "127.0.0.1:$($info.adb_port)"
& $Adb connect $serial
if ($LASTEXITCODE) { throw 'MuMu ADB connection failed' }
$id = [guid]::NewGuid().ToString('N')
$out = [IO.Directory]::CreateDirectory("$root/build/android-http/$id").FullName
"Evidence: $out"
$package = "com.neko233.feedprobe.p" + $id.Substring(0,20)
$component = "$package/com.blackengine.player.PlayerActivity"
$copy = [IO.Directory]::CreateDirectory("$out/project").FullName
$Project = (Resolve-Path -LiteralPath $Project).Path
if ((Get-Item -LiteralPath $Project).LinkType -or
    (Get-ChildItem -LiteralPath $Project -Recurse -Force -Attributes ReparsePoint)) { throw 'Linked project' }
foreach ($name in 'src','assets','game.settings.json','player.settings.json','wang.toml','blackengine.project.json') {
    Copy-Item -LiteralPath "$Project/$name" -Destination $copy -Recurse
}
$player = Get-Content "$copy/player.settings.json" -Raw | ConvertFrom-Json
$player.applicationId = $package
$player | ConvertTo-Json | Set-Content "$copy/player.settings.json" -Encoding utf8NoBOM
$feed = [IO.Directory]::CreateDirectory("$out/feed").FullName
$signer = [Security.Cryptography.ECDsa]::Create([Security.Cryptography.ECCurve+NamedCurves]::nistP256)
try {
    [IO.File]::WriteAllBytes("$out/public.der",$signer.ExportSubjectPublicKeyInfo())
    $settings = Get-Content "$copy/game.settings.json" -Raw | ConvertFrom-Json
    foreach ($v in 1,2) {
        $settings.speed = $v -eq 1 ? 1 : 3
        $settings.palette = $v - 1
        $settings | ConvertTo-Json | Set-Content "$copy/game.settings.json" -Encoding utf8NoBOM
        & "$root/tools/publish-bundle.ps1" -Project $copy -Version $v -Signer $signer -OutDir $feed
        Copy-Item "$feed/bundle.txt" "$out/v$v.txt"
    }
    Copy-Item "$Project/game.settings.json" "$copy/game.settings.json" -Force
    & "$root/tools/publish-bundle.ps1" -Graph "$copy/assets/game.graph.json" -Version 90 -Signer $signer -ApplicationId "$package.other" -OutDir "$out/other"
    Copy-Item "$out/other/bundle.txt" "$out/v90.txt"
} finally { $signer.Dispose() }
function Set-Generation([int]$Version) {
    [IO.File]::Copy("$out/v$Version.txt","$feed/pending")
    [IO.File]::Move("$feed/pending","$feed/bundle.txt",$true)
}
Set-Generation 1
$listener = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,0)
$listener.Start()
$port = $listener.LocalEndpoint.Port
$listener.Stop()
$url = ($RejectUntrustedTls ? 'https' : 'http') + "://127.0.0.1:$port"
$apk = "$out/apk/blackengine-game.apk"
& "$root/tools/player.ps1" android -Project $copy -OutDir "$out/apk" -UpdateUrl $url -PublicKey "$out/public.der" -Bundle *> "$out/build.log"
if (@(Select-String -LiteralPath "$out/build.log" -SimpleMatch 'HTTP update transport').Count -ne [int](!$RejectUntrustedTls)) { throw 'Incorrect HTTP warning count' }
$zip = [IO.Compression.ZipFile]::OpenRead($apk)
try {
    if ([bool]$zip.GetEntry('res/xml/be_network.xml') -eq $RejectUntrustedTls.IsPresent) { throw 'Unexpected network policy' }
    if ($zip.Entries.FullName -match '^lib/[^/]+/(?!libblackengine\.so$)') { throw 'Unexpected library' }
    $dex = [IO.StreamReader]::new($zip.GetEntry('classes.dex').Open(),[Text.Encoding]::ASCII)
    try {
        $classes = $dex.ReadToEnd()
        if ($classes -cmatch 'LogProbe|RollingLogTest' -or $classes -cnotmatch 'PlayerLog;') { throw 'Unexpected log instrumentation' }
    } finally { $dex.Dispose() }
    foreach ($abi in 'x86_64','arm64-v8a') {
        $lib = $zip.GetEntry("lib/$abi/libblackengine.so")
        $payload = [byte[]]::new($lib.Length)
        $stream = $lib.Open()
        try { $stream.ReadExactly($payload) } finally { $stream.Dispose() }
        if ([Text.Encoding]::ASCII.GetString($payload) -cmatch 'BEProbeForeign|libbevariant\.so|BEVariant ') {
            throw 'Test variant reference in a normal APK'
        }
    }
} finally { $zip.Dispose() }

function Resume-Probe {
    $focus = Device shell dumpsys window | Select-String 'mCurrentFocus='
    if (!($focus -match [regex]::Escape($component))) { throw 'Test app lost focus' }
    Device shell input keyevent KEYCODE_HOME
    Start-Sleep -Milliseconds 650
    Device shell am start -W --activity-reorder-to-front -n $component
    if ((Device shell pidof $package) -ne $appPid) { throw 'Unexpected process restart' }
}

$server = $null
$tlsJob = $null
$reverse = $installed = $false
try {
    if ($RejectUntrustedTls) {
        # No root installation, private key file, trust overrides or real network traffic.
        $listener = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,$port)
        $listener.Start()
        $tlsJob = Start-ThreadJob -ArgumentList $listener -ScriptBlock {
            param($socket)
            $key = [Security.Cryptography.RSA]::Create(2048)
            $req = [Security.Cryptography.X509Certificates.CertificateRequest]::new('CN=127.0.0.1',$key,'SHA256',[Security.Cryptography.RSASignaturePadding]::Pkcs1)
            $san = [Security.Cryptography.X509Certificates.SubjectAlternativeNameBuilder]::new()
            $san.AddIpAddress([Net.IPAddress]::Loopback)
            $req.CertificateExtensions.Add($san.Build())
            $cert = $req.CreateSelfSigned([datetimeoffset]::UtcNow.AddMinutes(-5),[datetimeoffset]::UtcNow.AddHours(1))
            try {
                $peer = $socket.AcceptTcpClient()
                $peer.ReceiveTimeout = 8000
                $probe = [byte[]]::new(1)
                if ($peer.Client.Receive($probe,[Net.Sockets.SocketFlags]::Peek) -ne 1 -or $probe[0] -ne 22) { throw 'Not a TLS handshake' }
                $stream = [Net.Security.SslStream]::new($peer.GetStream(),$false)
                try { $stream.AuthenticateAsServer($cert) }
                catch { 'Untrusted handshake aborted'; return }
                'Unexpected connection'
            } finally {
                if ($peer) { $peer.Dispose() }
                $cert.Dispose()
                $key.Dispose()
            }
        }
    } else {
        $server = Start-Process pwsh -WindowStyle Hidden -PassThru -RedirectStandardOutput "$out/server.log" -RedirectStandardError "$out/server.err" -ArgumentList @(
            '-NoProfile','-File',('"' + $root + '/tools/serve-feed.ps1"'),'-Directory',('"' + $feed + '"'),'-Port',$port)
        $deadline = [datetime]::UtcNow.AddSeconds(10)
        while (!(Select-String -Path "$out/server.log" -SimpleMatch 'Feed ready:')) {
            if ($server.HasExited -or [datetime]::UtcNow -gt $deadline) { throw 'Local host did not start' }
            Start-Sleep -Milliseconds 150
        }
    }
    & $Adb -s $serial reverse --no-rebind "tcp:$port" "tcp:$port"
    if ($LASTEXITCODE) { throw 'Cannot reserve requested ADB reverse tunnel' }
    $reverse = $true
    $found = & $Adb -s $serial shell pm list packages $package
    if ($LASTEXITCODE -or $found) { throw 'Expected unused temporary app ID' }
    & $Adb -s $serial install $apk
    if ($LASTEXITCODE) { throw 'Temporary app did not install' }
    $installed = $true
    & "$PSScriptRoot/verify-mumu.ps1" -Manager $Manager -Instance $Instance -Adb $Adb -Package $package -Apk $apk -Installed -EvidenceDir $out -Game -Sprites > "$out/verify.log"
    . "$PSScriptRoot/tests/mumu-helpers.ps1"
    $appPid = $report.processId
    if ($RejectUntrustedTls) {
        Wait-Log 'BE4 rejected update: SSLHandshakeException'
        $live = Device logcat -d "--pid=$appPid" -s 'BlackEngine:I'
        $live | Set-Content "$out/tls.log"
        if (!(Wait-Job -Job $tlsJob -Timeout 12) -or $live -match 'BE4 (active|transfer)' -or
            (Receive-Job $tlsJob) -cne 'Untrusted handshake aborted') {
            throw 'Invalid TLS transport result'
        }
        "Self-signed HTTPS refused on MuMu PID $appPid, $package"
        return
    }
    Wait-Log 'BE4 active v1 .*group=main layers=1 speed=1'
    Capture 'baseline'
    Set-Generation 90
    Resume-Probe
    Wait-Log 'BE4 rejected update: SecurityException'
    Set-Generation 2
    Resume-Probe
    Wait-Log 'BE4 active v2 .*group=night layers=1 speed=3'
    Capture 'night'
    $live = Device logcat -d "--pid=$appPid" -s 'BlackEngine:I'
    $live | Set-Content "$out/live.log"
    if ($live -match 'BE4 (active|transfer) v90' -or (Device shell pidof $package) -ne $appPid) { throw 'Bad generation or restart' }
    Device reverse --remove "tcp:$port"
    $reverse = $false
    $old = $appPid
    Restart-TestPlayer
    Wait-Log 'BE4 restored v2'
    Wait-Log 'BE4 active v2 .*group=night layers=1 speed=3'
    Wait-Log 'BE4 rejected update: (?:ConnectException|SocketException|IOException)'
    Capture 'offline'
    Device logcat -d "--pid=$appPid" -s 'BlackEngine:I' | Set-Content "$out/offline.log"
    "Signed HTTP passed, same PID $old, offline PID $appPid, $package"
} finally {
    $listener.Stop()
    if ($tlsJob) { Remove-Job -Job $tlsJob -Force }
    if ($installed) { & $Adb -s $serial uninstall $package }
    if ($reverse) { & $Adb -s $serial reverse --remove "tcp:$port" }
    if ($server -and !$server.HasExited) { $server.Kill(); $server.WaitForExit() }
}
