#requires -Version 7.7
# Opt-in, disposable BlueStacks proof. No resident apps or system trust are modified.
param([Parameter(Mandatory)][string]$BaseApk)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
. "$root/scripts/guard.ps1"
$hostInfo=& "$PSScriptRoot/resolve-host.ps1" -Root $root | ConvertFrom-Json
if(!$IsMacOS -or $hostInfo.provider -cne 'bluestacks'){throw 'The disposable proof uses configured macOS BlueStacks'}
$adb=$hostInfo.adb
$serial=$hostInfo.serial
if(!$serial){$serial=(& "$PSScriptRoot/bluestacks-device.ps1" -Adb $adb | ConvertFrom-Json).device}
function Device([string[]]$argsForDevice) {
    $log=& $adb -s $serial @argsForDevice 2>&1
    if($LASTEXITCODE){throw "ADB '$($argsForDevice[0])' failed: $($log -join ' ')"}
    return $log
}
$nonce=[guid]::NewGuid().ToString('N')
$app='com.blackengine.presentationproof.p'+$nonce.Substring(0,24)
$work=Join-Path $root "build/android-presentation-proof/$nonce"
$null=[IO.Directory]::CreateDirectory($work)
$server=$null;$reversed='';$installed=$false
$cert="$work/localhost.pem"
$privateKey="$work/temporary-tls.key"
$publisher=[Security.Cryptography.ECDsa]::Create([Security.Cryptography.ECCurve+NamedCurves]::nistP256)
try {
    $project="$work/Game"
    $null=& "$root/tools/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -ApplicationId $app -Project $project
    $identity=& "$root/tools/player-identity.ps1" -Project $project
    $null=& "$root/tools/cinematic.ps1" import signal-pursuit $project
    $asset='assets/cinematics/signal-pursuit/main.cinematic.json'
    $timeline=Get-Content -LiteralPath "$project/$asset" -Raw | ConvertFrom-Json -AsHashtable
    $timeline.fades=@()
    $timeline.captions[0].startMs=0
    [IO.File]::WriteAllText("$project/$asset",($timeline | ConvertTo-Json -Depth 20 -Compress))
    $dir="$work/feed"
    function Publish([int]$Version,[int]$Brightness) {
        $post=[ordered]@{format='be.post/1';enabled=$true;brightness=$Brightness;contrast=256;saturation=256
            vignette_strength=0;vignette_radius=256;bloom_threshold=190;bloom_strength=0;tonemap=$false}
        [IO.File]::WriteAllText("$project/assets/post.json",($post|ConvertTo-Json -Compress))
        $null=& "$root/tools/publish-presentation.ps1" -Project $project -Timeline $asset -Signer $publisher `
            -Version $Version -Channel main -OutDir $dir
    }
    Publish 1 6
    [IO.File]::WriteAllBytes("$work/publisher.der",$publisher.ExportSubjectPublicKeyInfo())
    $stage="$work/stage"
    $null=[IO.Directory]::CreateDirectory("$stage/src")
    $entry="$stage/src/PlayerGeometry.wang"
    [IO.File]::WriteAllText($entry,'@Version("1") fn main() {}')
    $modules=& "$root/tools/build-wanglib.ps1" -Action Build -Platform android -Source $project -PlayerEntry $entry -Out "$work/wbc" | ConvertFrom-Json
    if(!$modules.wbcComplete){throw "Android fixture WBC is incomplete: $($modules.blocked)"}
    $null=& "$root/tools/cook-scene.ps1" -Scene "$project/assets/main.scene" -OutFile "$work/base.bemesh"
    $archive=[IO.Compression.ZipFile]::OpenRead((Resolve-Path -LiteralPath $BaseApk).Path)
    try {
        $atlas=$archive.GetEntry('assets/base.betex')
        if(!$atlas -or $atlas.Length -gt 16MB){throw 'Expected the verified Demo3D companion atlas'}
        [IO.Compression.ZipFileExtensions]::ExtractToFile($atlas,"$work/base.betex",$false)
    }finally{$archive.Dispose()}
    $openssl=(Get-Command openssl -CommandType Application | Select-Object -First 1).Source
    $null=Invoke-BeProcess $openssl @('req','-x509','-newkey','rsa:2048','-noenc','-days','1','-subj','/CN=127.0.0.1',
        '-addext','subjectAltName=IP:127.0.0.1','-addext','basicConstraints=critical,CA:TRUE',
        '-keyout',$privateKey,'-out',$cert) 30 -SlotWaitSeconds 25
    $listener=[Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,0)
    $listener.Start();$localPort=$listener.LocalEndpoint.Port;$listener.Stop()
    $processInfo=[Diagnostics.ProcessStartInfo]::new()
    $processInfo.FileName=$openssl
    $processInfo.UseShellExecute=$false
    $processInfo.WorkingDirectory=$dir
    $processInfo.RedirectStandardOutput=$true
    $processInfo.RedirectStandardError=$true
    foreach($arg in @('s_server','-accept',"127.0.0.1:$localPort",'-cert',$cert,'-key',$privateKey,'-quiet','-WWW')){
        $processInfo.ArgumentList.Add($arg)
    }
    $server=[Diagnostics.Process]::Start($processInfo)
    $null=$server.StandardOutput.ReadToEndAsync()
    $null=$server.StandardError.ReadToEndAsync()
    $port=(@(Device @('reverse','tcp:0',"tcp:$localPort")) -join '').Trim()
    if($port -cnotmatch '\A[1-9][0-9]{1,4}\z'){throw 'Could not reserve a disposable Android reverse endpoint'}
    $reversed="tcp:$port"
    $build=@{Project=$project;Entry=$entry;ModuleDirectory="$work/wbc";Game=$true;Package=$app;Label=$identity.title
        VersionCode=$identity.build;VersionName=$identity.version;BaseScene="$work/base.bemesh";BaseTexture="$work/base.betex"
        OutDir="$work/apk";PresentationUrl="https://127.0.0.1:$port";PresentationPublicKey="$work/publisher.der"
        PresentationChannel='main';PresentationLoopbackCA=$cert}
    $null=& "$root/tools/pack-apk.wang.ps1" @build
    if((& $adb -s $serial shell pm path $app 2>$null) -match 'package:'){throw 'Disposable package already exists'}
    $null=Device @('install',"$work/apk/blackengine-game.apk")
    $installed=$true
    function Launch {
        $null=Device @('shell','am','start','-W','-n',"$app/com.blackengine.player.PlayerActivity",'--ez','beProbe','true')
        $pidForApp=(@(Device @('shell','pidof',$app)) -join '').Trim()
        if($pidForApp -notmatch '^\d+$'){throw 'Presentation proof did not launch'}
        return $pidForApp
    }
    function Await-Revision([string]$AppPid,[int]$Revision,[string]$Name){
        $deadline=[DateTimeOffset]::UtcNow.AddSeconds(35)
        do {
            $logs=@(Device @('logcat','-d',"--pid=$AppPid",'-s','BlackEngine:I','AndroidRuntime:E'))
            if($logs -match 'FATAL EXCEPTION'){break}
            if(($logs -match "BEPRES1 active v$Revision\b") -and ($logs -match 'Wang AOT tick=0 frame=')){break}
            Start-Sleep -Milliseconds 300
        }while([DateTimeOffset]::UtcNow -lt $deadline)
        $logs|Set-Content -LiteralPath "$work/$Name.log"
        if(!($logs -match "BEPRES1 active v$Revision\b") -or !($logs -match 'Wang AOT tick=0 frame=') -or ($logs -match 'FATAL EXCEPTION')){
            $milestones=($logs | Where-Object {$_ -match 'BEPRES1|Vulkan 1\.0|Wang AOT|FATAL EXCEPTION|SSLHandshake'} |
                Select-Object -Last 8) -join "`n"
            throw "Android revision $Revision did not complete. Log $work/$Name.log`n$milestones"
        }
        $remote="/data/local/tmp/be-presentation-$nonce-$Name.png"
        try {
            $null=Device @('shell','screencap','-p',$remote)
            $null=Device @('pull',$remote,"$work/$Name.png")
        }finally{$null=Device @('shell','rm','-f',$remote)}
    }
    $running=Launch
    Await-Revision $running 1 'accepted-1'
    Publish 2 40
    Await-Revision $running 2 'accepted-2'
    $null=Device @('reverse','--remove',$reversed)
    $reversed=''
    $null=Device @('shell','am','force-stop',$app)
    Await-Revision (Launch) 2 'restored-2'
    [ordered]@{ok=$true;host='BlueStacks Android arm64 Vulkan';package=$app;httpsVersions=2;offlineVersion=2;proof=$work}|ConvertTo-Json -Compress
}finally{
    if($installed){$null=& $adb -s $serial uninstall $app}
    if($reversed){$null=& $adb -s $serial reverse --remove $reversed}
    if($server){if(!$server.HasExited){$server.Kill($true)};$server.Dispose()}
    [IO.File]::Delete($privateKey)
    $publisher.Dispose()
}
