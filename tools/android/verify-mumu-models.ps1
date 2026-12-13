#requires -Version 7.5
# Offline GLB cook only. Publish real BE4 catalogs to one disposable, network-free development package.
param(
    [string]$Manager = 'C:\IDE\Netease\MuMu\nx_main\MuMuManager.exe',
    [ValidateRange(0,999)][int]$Instance = 0,
    [string]$Adb = 'adb.exe'
)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path "$PSScriptRoot/../..").Path
$out = [IO.Directory]::CreateDirectory("$root/build/android-models").FullName
$fixture = [IO.Directory]::CreateDirectory((Join-Path $out ([IO.Path]::GetRandomFileName()))).FullName
$feed = "$fixture/feed"
$graph = "$root/assets/models.graph.json"
function Publish-Bytes([byte[]]$Bytes,[string]$Extension) {
    $digest = [Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData($Bytes))
    [IO.File]::WriteAllBytes("$feed/$digest.$Extension",$Bytes)
    return $digest
}
function Publish-Variant([int]$Version,[byte[]]$Payload) {
    $hashes = for ($i=0; $i -lt $Payload.Length; $i+=262144) {
        $part = [byte[]]::new([Math]::Min(262144,$Payload.Length-$i))
        [Buffer]::BlockCopy($Payload,$i,$part,0,$part.Length)
        Publish-Bytes $part bechunk
    }
    $catalog = $rows -creplace '^BPK2:10000:main$','BPK2:10000:night'
    $row = "A:$($nightId):BE2:$($Payload.Length):$($hashes -join ',')"
    $catalog = $catalog -creplace "^A:$($nightId):BE2:.*$",$row
    if ($row -cnotin $catalog) { throw 'Night scene not in signed catalog' }
    $digest = Publish-Bytes ([Text.Encoding]::ASCII.GetBytes(($catalog -join [char]10))) becat
    $message = "BE4:$($Version):$digest"
    $sig = $signer.SignData([Text.Encoding]::ASCII.GetBytes($message),'SHA256',[Security.Cryptography.DSASignatureFormat]::IeeeP1363FixedFieldConcatenation)
    [IO.File]::WriteAllText("$fixture/v$Version.txt",$message + ':' + [Convert]::ToBase64String($sig))
}
$signer = [Security.Cryptography.ECDsa]::Create([Security.Cryptography.ECCurve+NamedCurves]::nistP256)
try {
    [IO.File]::WriteAllBytes("$fixture/public.der",$signer.ExportSubjectPublicKeyInfo())
    & "$root/tools/publish-bundle.ps1" -Graph $graph -Version 1 -Signer $signer -OutDir $feed -CookCache "$fixture/cache"
    Copy-Item "$feed/bundle.txt" "$fixture/v1.txt"
    $rows = Get-Content (Get-ChildItem "$feed/*.becat").FullName
    $plan = & "$root/tools/cook-graph.ps1" -Graph $graph -Cache "$fixture/cache"
    $baseScene = $plan.Assets[$plan.Slots.main.scene].Path
    $baseTexture = $plan.Assets[$plan.Slots.main.texture].Path
    $nightId = $plan.Slots.night.scene
    $main = [IO.File]::ReadAllBytes($baseScene)
    $night = [IO.File]::ReadAllBytes($plan.Assets[$nightId].Path)
    $mainCount = [int](($main.Length/4-120)/33)
    $nightCount = [int](($night.Length/4-120)/33)
    if ($mainCount -eq $nightCount -or [BitConverter]::ToSingle($main,84) -ne -16777216 -or
        [BitConverter]::ToSingle($night,84) -ne -16777216) { throw 'Expected two distinct model meshes with behavior' }
    # v2 changes only the GPU vertex stream: copy the entire main camera, light and behavior table.
    $geometryOnly = $night.Clone()
    [Buffer]::BlockCopy($main,0,$geometryOnly,0,480)
    & "$root/tools/update-player.ps1" -Scene -ValidatePayload $geometryOnly -PairedTexture ([IO.File]::ReadAllBytes($baseTexture))
    Publish-Variant 2 $geometryOnly
    Publish-Variant 3 $night
    $damaged = $night.Clone()
    [BitConverter]::GetBytes([single]::NaN).CopyTo($damaged,480)
    Publish-Variant 4 $damaged
} finally { $signer.Dispose() }

$name = 'com.neko233.blackengine.test' + [guid]::NewGuid().ToString('N').Substring(0,10)
$package = "$name.dev"
$component = "$package/com.blackengine.player.PlayerActivity"
$remote = "/sdcard/Android/data/$package/files/feed"
& "$root/tools/pack-apk.wang.ps1" -Package $name -OutDir $out -PublicKey "$fixture/public.der" -DevelopmentFeed -Bundle -BaseScene $baseScene -BaseTexture $baseTexture
& "$PSScriptRoot/verify-mumu.ps1" -Manager $Manager -Instance $Instance -Adb $Adb -Package $package -Apk "$out/blackengine-game-dev.apk" -EvidenceDir $out
. "$PSScriptRoot/tests/mumu-helpers.ps1"
function Switch-Catalog([int]$Version,[int]$Count,[string]$Group) {
    Device push "$fixture/v$Version.txt" "$remote/bundle.tmp"
    Device shell mv "$remote/bundle.tmp" "$remote/bundle.txt"
    if ($Version -eq 4) {
        Wait-Log 'BE4 rejected update: IllegalArgumentException: float range'
    } else {
        Wait-Log "BE4 active v$Version triangles=$Count .* group=$Group layers=2"
    }
    Start-Sleep -Milliseconds 200
    Capture "v$Version"
}
function Frame-Hash([string]$File) { (Get-FileHash -LiteralPath "$out/$File.png").Hash }
try {
    $appPid = $report.processId
    if ($report.bundledSceneSha256 -ne (Get-FileHash $baseScene).Hash -or $report.bundledTriangles -ne $mainCount) {
        throw 'Cooked model was not used for the initial draw'
    }
    Wait-Log 'Behavior initial id=10 age=0 phase=0'
    # Choose the same near-front pose for comparison. The real primary action freezes spin.
    $start = Device logcat -d -v epoch "--pid=$appPid" -s 'BlackEngine:I' |
        Select-String 'Wang AOT tick=0 ' | Select-Object -Last 1
    $epoch = [double]::Parse($start.Line.Trim().Split(' ')[0],[Globalization.CultureInfo]::InvariantCulture)*1000
    $now = [double](Device shell date '+%s%3N')
    Start-Sleep -Milliseconds ((($epoch + 5550 - $now) % 6000 + 6000) % 6000)
    Invoke-TestInput tap 300 300
    Wait-Log 'Behavior primary id=20 age=0 phase=[0-9]+ .* paused=false'
    Start-Sleep -Milliseconds 200
    Capture 'embedded'
    Device shell mkdir -p $remote
    foreach ($file in Get-ChildItem "$feed" -File | Where-Object Extension -In '.becat','.bechunk') {
        Device push $file.FullName "$remote/$($file.Name)"
    }
    Switch-Catalog 1 $mainCount main
    if ((Frame-Hash embedded) -ne (Frame-Hash v1)) { throw 'Signed main differs from the embedded model' }
    Switch-Catalog 2 $nightCount night
    if ((Frame-Hash v1) -eq (Frame-Hash v2)) { throw 'Changing only the GPU vertex stream did not change the screen' }
    Switch-Catalog 3 $nightCount night
    Switch-Catalog 4 $nightCount night
    if ((Frame-Hash v3) -ne (Frame-Hash v4)) { throw 'Signed malformed BE2 changed the live frame' }
    if ((Device shell pidof $package) -ne $appPid) { throw 'Player restarted during model replacement' }
    $lines = Device logcat -d "--pid=$appPid" -s 'BlackEngine:I'
    $lines | Set-Content "$out/live.log" -Encoding utf8NoBOM
    $before = @($lines | Select-String 'Behavior before (id=20 age=\d+ phase=\d+)' | ForEach-Object { $_.Matches[0].Groups[1].Value })
    $after = @($lines | Select-String 'Behavior retained (id=20 age=\d+ phase=\d+)' | ForEach-Object { $_.Matches[0].Groups[1].Value })
    if ($before.Count -ne 3 -or ($before -join ';') -ne ($after -join ';') -or $lines -match 'BE4 active v4') {
        throw 'Behavior cursor changed or invalid model committed'
    }
    Device shell mv $remote "$remote.offline"
    Restart-TestPlayer
    Wait-Log 'BE4 restored v3'
    Wait-Log 'BE4 rejected update: FileNotFoundException'
    Wait-Log "BE4 active v3 triangles=$nightCount .* group=night layers=2"
    Wait-Log 'Behavior initial id=30 age=0 phase=0'
    Capture 'offline'
    Device logcat -d "--pid=$appPid" -s 'BlackEngine:I' | Set-Content "$out/offline.log" -Encoding utf8NoBOM
    "Android bundled model verified: triangles $mainCount -> $nightCount; retained $($after -join '; '); rejected v4 and cold-restored v3"
} finally {
    Device uninstall $package
}
