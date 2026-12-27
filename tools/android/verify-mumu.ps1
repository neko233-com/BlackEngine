#requires -Version 7.4
# A device test, not a static APK probe. Do not install on an arbitrary attached phone.
param(
    [string]$Manager = 'C:\IDE\Netease\MuMu\nx_main\MuMuManager.exe',
    [ValidateRange(0,999)][int]$Instance = 0,
    [string]$Adb = 'adb.exe',
    [int[]]$KeyboardMap,
    [string]$Apk, [string[]]$SplitApks, [string]$EvidenceDir, [switch]$AllowStatic, [switch]$Game, [switch]$Sprites, [switch]$ReferenceGame,
    [string]$Label, [string]$VersionName, [int]$VersionCode, [switch]$Installed,
    [ValidatePattern('\A[a-zA-Z][a-zA-Z0-9_]*(\.[a-zA-Z][a-zA-Z0-9_]*)+\z')]
    [string]$Package = 'com.neko233.blackengine.game'
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/build-tooling/vulkan-package.ps1"
if ($PSBoundParameters.ContainsKey('SplitApks') -and (!$Installed -or !$Apk -or !$SplitApks)) {
    throw 'SplitApks requires -Installed and the matching base -Apk'
}
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
if ($Game -and $Package -cne 'com.neko233.blackengine.game') {
    if (!$Apk) { $Apk = "$root/dist/projects/$Package/android/blackengine-game.apk" }
    if (!$EvidenceDir) { $EvidenceDir = "$root/build/android-projects/$Package" }
}
if (!$Apk) { $Apk = $Sprites ? "$root/dist/sprites/blackengine-game.apk" : "$root/dist/blackengine-game.apk" }
$Apk = (Resolve-Path -LiteralPath $Apk).Path
if (!$EvidenceDir) { $EvidenceDir = $Sprites ? "$root/build/android-sprites-validation" : "$root/build/android-validation" }
$evidence = (New-Item -Path $EvidenceDir -ItemType Directory -Force).FullName

$zip = [IO.Compression.ZipFile]::OpenRead($Apk)
try {
    Assert-VulkanPackage $zip -Sprites ([bool]$Sprites)
    $record = $zip.GetEntry('assets/player.identity.json')
    $expected = $null
    if ($record) {
        if ($record.Length -gt 4096) { throw 'Oversize APK identity' }
        $reader = [IO.StreamReader]::new($record.Open(), [Text.UTF8Encoding]::new($false,$true))
        try { $expected = $reader.ReadToEnd() | ConvertFrom-Json -AsHashtable }
        finally { $reader.Dispose() }
        if ($expected.applicationId -cne $Package -or
            ($PSBoundParameters.ContainsKey('VersionName') -and $expected.version -cne $VersionName) -or
            ($PSBoundParameters.ContainsKey('VersionCode') -and $expected.build -ne $VersionCode) -or
            ($PSBoundParameters.ContainsKey('Label') -and ![string]::Equals($expected.title,$Label,[StringComparison]::Ordinal))) {
            throw 'APK identity does not match the requested package, version or title'
        }
    } elseif ($Game -or $PSBoundParameters.ContainsKey('VersionName') -or $PSBoundParameters.ContainsKey('VersionCode') -or
            $PSBoundParameters.ContainsKey('Label')) { throw 'Missing expected APK identity' }
    $libraries = $zip
    $splitHashes = @()
    if ($SplitApks) {
        if ($zip.Entries.FullName -match '^lib/') { throw 'Unexpected native libraries in base split' }
        $abiSplit = $null
        foreach ($file in $SplitApks) {
            $split = [IO.Compression.ZipFile]::OpenRead($file)
            try {
                if ($split.Entries.FullName -match '\.(wasm|html?|m?js|dex)$') { throw 'Unexpected code in config split' }
                $libs = @($split.Entries.FullName -cmatch '^lib/')
                if ($libs.Count) {
                    if ($abiSplit -or $libs.Count -ne 2 -or $libs -cnotcontains 'lib/x86_64/libblackengine.so' -or
                        $libs -cnotcontains 'lib/x86_64/libwang_embed.so') {
                        throw 'Invalid MuMu native split'
                    }
                    $abiSplit = $file
                }
            } finally { $split.Dispose() }
            $splitHashes += (Get-FileHash -LiteralPath $file).Hash
        }
        if (!$abiSplit) { throw 'Missing MuMu native split' }
        $libraries = [IO.Compression.ZipFile]::OpenRead($abiSplit)
    }
    try {
        $abis = $SplitApks ? @('x86_64') : @('x86_64','arm64-v8a')
        foreach ($abi in $abis) {
            if (!$libraries.GetEntry("lib/$abi/libwang_embed.so")) { throw "Missing $abi Wang Embed runtime" }
            $item = $libraries.GetEntry("lib/$abi/libblackengine.so")
            if (!$item) { throw "Missing $abi native library" }
            $stream = $item.Open()
            try {
                $header = [byte[]]::new(20)
                $stream.ReadExactly($header)
                $machine = if ($abi -eq 'arm64-v8a') { 183 } else { 62 }
                if ([Convert]::ToHexString($header,0,6) -ne '7F454C460201' -or [BitConverter]::ToUInt16($header,18) -ne $machine) {
                    throw "Invalid ELF64 ABI: $abi"
                }
            } finally { $stream.Dispose() }
        }
    } finally { if ($SplitApks) { $libraries.Dispose() } }
    if ($zip.Entries.FullName -match '\.(wasm|html?|m?js)$') { throw 'Web payload in Android APK' }
    $base = $zip.GetEntry('assets/base.betex')
    if ($base) {
        if ($base.Length -gt 16777228) { throw 'Bundled texture too large' }
        $stream = $base.Open()
        try {
            $pixels = [byte[]]::new($base.Length)
            $stream.ReadExactly($pixels)
            & "$root/tools/update-player.ps1" -Texture -ValidatePayload $pixels
            if ($pixels[3] -eq 50) {
                $size = "$([BitConverter]::ToUInt16($pixels,4))x$([BitConverter]::ToUInt16($pixels,6))"
                $depth = [BitConverter]::ToUInt32($pixels,8)
            } else {
                $size = "$([BitConverter]::ToUInt32($pixels,4))x$([BitConverter]::ToUInt32($pixels,8))"
                $depth = 1
            }
            $textureHash = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($pixels))
        } finally { $stream.Dispose() }
    }
    if ($Sprites -and (!$Game -or !$base -or $size -ne '512x512' -or $depth -ne 1 -or $pixels[3] -ne 49)) {
        throw 'Sprites require Game with a BTX1 512x512 atlas'
    }
    $sceneHash = $triangles = $null
    $baseMesh = $zip.GetEntry('assets/base.bemesh')
    if ($baseMesh) {
        if ($baseMesh.Length -lt 216 -or $baseMesh.Length -gt 138674680 -or
            @($zip.Entries | Where-Object FullName -CEQ 'assets/base.bemesh').Count -ne 1) {
            throw 'Invalid or ambiguous bundled BE2 asset'
        }
        $stream = $baseMesh.Open()
        try {
            $mesh = [byte[]]::new($baseMesh.Length)
            $stream.ReadExactly($mesh)
            $needed = 0
            & "$root/tools/update-player.ps1" -Scene -ValidatePayload $mesh -LayerCount ([ref]$needed)
            if ($needed -gt ($base ? $depth : 1)) { throw 'Missing bundled texture layer' }
            $sceneHash = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($mesh))
            $offset = [BitConverter]::ToSingle($mesh,84) -eq -16777216 ? 120 : 21
            $triangles = [int](($mesh.Length/4 - $offset) / 33)
        } finally { $stream.Dispose() }
    }
    if ($Game -and !$baseMesh) { throw 'Project game requires a bundled BE2' }
    if ($ReferenceGame -and !$Game) { throw 'ReferenceGame requires -Game' }
    $baseAudio = $zip.GetEntry('assets/base.beaudio')
    if ($baseAudio) {
        if ($baseAudio.Length -gt 6291456) { throw 'Bundled audio too large' }
        $stream = $baseAudio.Open()
        try {
            $bank = [byte[]]::new($baseAudio.Length)
            $stream.ReadExactly($bank)
            & "$root/tools/update-player.ps1" -Audio -ValidatePayload $bank
            $audioHash = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bank))
            $cues = [BitConverter]::ToUInt32($bank,8)
            $second = 20 + 4 * [BitConverter]::ToUInt32($bank,16)
            $hasSecond = $cues -ge 2 -and [BitConverter]::ToUInt32($bank,$second) -eq 2
        } finally { $stream.Dispose() }
    }
    $reader = [IO.StreamReader]::new($zip.GetEntry('classes.dex').Open(), [Text.Encoding]::ASCII)
    try {
        if ($reader.ReadToEnd() -match 'android/webkit/WebView') { throw 'WebView reference in player' }
    } finally { $reader.Dispose() }
    if (!$zip.GetEntry('assets/modules/gameplay.wanglib')) { throw 'Native Wang Embed APK is missing gameplay.wanglib' }
} finally { $zip.Dispose() }

function Get-InstanceInfo {
    $info = & $Manager info -v $Instance | ConvertFrom-Json
    if ($LASTEXITCODE -or $info.error_code -ne 0 -or $info.index -ne $Instance) { throw 'MuMu instance unavailable' }
    return $info
}
$info = Get-InstanceInfo
if (!$info.is_process_started) {
    & $Manager control -v $Instance launch
    if ($LASTEXITCODE) { throw 'MuMu launch failed' }
}
$deadline = [datetime]::UtcNow.AddSeconds(100)
do {
    $info = Get-InstanceInfo
    if ($info.is_android_started) { break }
    Start-Sleep 2
} while ([datetime]::UtcNow -lt $deadline)
if (!$info.is_android_started -or $info.adb_host_ip -ne '127.0.0.1' -or !$info.adb_port) { throw 'MuMu ADB not ready' }
$serial = "127.0.0.1:$($info.adb_port)"
& $Adb connect $serial
if ($LASTEXITCODE) { throw 'ADB connect failed' }

function Device {
    $result = & $Adb -s $serial @args
    if ($LASTEXITCODE) { throw "ADB failed: $($args -join ' ')" }
    return $result
}
if ((Device shell getprop sys.boot_completed) -ne '1') { throw 'MuMu not booted' }
$sha = (Get-FileHash -LiteralPath $Apk).Hash
if (!$Installed) { Device install -r $Apk }
$paths = @(Device shell pm path $Package)
if ($paths.Count -ne 1 + $splitHashes.Count) { throw 'Installed APK set size differs' }
$installedSplits = @()
$installedSha = $null
foreach ($path in $paths) {
    if ($path -cnotmatch '^package:(/data/app/[-a-zA-Z0-9_./=~]+/(base|split_[-a-zA-Z0-9_.]+)\.apk)$') {
        throw 'Invalid installed APK path'
    }
    $name = $Matches[2]
    $digest = ((Device shell sha256sum $Matches[1]) -split '\s+')[0]
    if ($name -ceq 'base') { $installedSha = $digest }
    else { $installedSplits += $digest }
}
if (($splitHashes.Count -ne $installedSplits.Count) -or (Compare-Object $splitHashes $installedSplits)) {
    throw 'Installed split APK digests differ'
}
if ($installedSha -ne $sha) { throw 'Installed APK digest differs from tested artifact' }
$component = "$Package/com.blackengine.player.PlayerActivity"
$probeArgs = if ($ReferenceGame) { @('--ez','beGameProbe','true') }
$launch = Device shell am start -W -S -n $component --ez beProbe true @probeArgs
if (!($launch -match 'Status: ok')) { throw 'Native player failed to launch' }
$processId = Device shell pidof $Package
if (!$processId) { throw 'No native player process' }
$deadline = [datetime]::UtcNow.AddSeconds(90)
do {
    Start-Sleep 1
    $lines = Device logcat -d "--pid=$processId" -s 'BlackEngine:I'
    $readbacks = @{}
    foreach ($line in $lines) {
        if ($line -match 'Wang AOT tick=(0|24) frame=([0-9a-f]+)') { $readbacks[$Matches[1]] = $Matches[2] }
    }
    if ((Device shell pidof $Package) -ne $processId) { throw 'Native player exited while measuring GPU frames' }
    if ($readbacks.Count -eq 2 -and ($lines -match 'frames=120 avgCpuUs=')) { break }
} while ([datetime]::UtcNow -lt $deadline)
if ($readbacks.Count -ne 2 -or !($lines -match 'frames=120 avgCpuUs=') -or (Device shell pidof $Package) -ne $processId) {
    throw 'Missing native readbacks, submission timing or player process'
}
$identity = $null
if ($expected) {
    # The Android package manager resolves resources and version values independently of our signed JSON.
    $msg = $lines | Where-Object { $_ -cmatch 'Android identity package=' } | Select-Object -Last 1
    if (!$msg -or $msg -cnotmatch 'Android identity package=(\S+) version=(\S+) build=(\d+) uid=(\d+) directory=(\S+) firstBuild=(\d+) restored=(true|false) title64=([A-Za-z0-9+/]+=*)$') {
        throw 'No device identity probe'
    }
    $identity = [ordered]@{
        applicationId = $Matches[1]
        version = $Matches[2]
        build = [int]$Matches[3]
        uid = [int]$Matches[4]
        storage = $Matches[5]
        firstBuild = [int]$Matches[6]
        restored = $Matches[7] -ceq 'true'
        title = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($Matches[8]))
    }
    if ($identity.applicationId -cne $Package -or $identity.build -ne $expected.build -or
        $identity.version -cne $expected.version -or ![string]::Equals($identity.title,$expected.title,[StringComparison]::Ordinal) -or
        !$identity.storage.EndsWith("/$Package/no_backup",[StringComparison]::Ordinal)) {
        throw 'Device title, version, package or storage differs from the signed player identity'
    }
}
if (!$AllowStatic -and $readbacks.'0' -eq $readbacks.'24') { throw 'Missing changing native frames' }
$drawPattern = $Sprites ? 'pipeline=sprites' : 'triangles=[1-9][0-9]*'
if (!($lines -match "Vulkan 1\.0 renderer=\S.* $drawPattern probe=true")) { throw 'Missing native Vulkan draw' }
$instanceCounts = @{}
if ($Sprites) {
    foreach ($line in $lines) {
        if ($line -match 'Wang GPU sprite instances=(\d+) draws=1 size=\d+x\d+ frame=(0|24|119) ') {
            $count = [int]$Matches[1]
            if ($count -lt 1 -or $count -gt 1024) { throw 'Invalid sprite instance count' }
            $instanceCounts[$Matches[2]] = $count
        }
    }
    if ($instanceCounts.Count -ne 3) { throw 'No complete instanced gameplay draw sequence' }
}
if ($baseMesh) {
    if (!($lines -match "BE2 bundled sha256=$sceneHash bytes=$($mesh.Length)\b") -or
        (!$Sprites -and !($lines -match "Vulkan 1\.0 renderer=\S.* triangles=$triangles probe=true"))) {
        throw 'Bundled BE2 digest or initial draw count mismatch'
    }
} elseif ($lines -match 'BE2 bundled') { throw 'Unexpected bundled BE2' }
if ($Game -and !($lines -match 'Wang game v[0-9]+ steps=0 buttons=0 .* frame=0')) { throw 'Missing Wang project state' }
$reference = $Sprites ? 'Wang AOT sprite movement and reset passed' : 'Wang AOT 24 right, pickup and reset passed'
if ($ReferenceGame -and !($lines -match $reference)) { throw 'Wang project reference probe failed' }
if (!($lines -match 'Wang AOT behavior vectors passed')) { throw 'Wang behavior step was not verified' }
if ($base -and !($lines -match "BE3 bundled size=$size layers=$depth\b")) { throw "Bundled GPU texture not loaded: $size" }
$focus = Device shell dumpsys window windows | Select-String 'mCurrentFocus='
if (!$focus) { $focus = Device shell dumpsys window | Select-String 'mCurrentFocus=' }
if (!($focus -match [regex]::Escape($component))) { throw 'MuMu player is not foreground; refusing screenshot' }
& $Adb -s $serial exec-out screencap -p > "$evidence/mumu.png"
if ($LASTEXITCODE) { throw 'Screenshot capture failed' }
# A custom object may lie outside the fixed readback patch. Inspect the full foreground
# surface, not a fixed palette, number of colors or reference geometry.
$image = [Drawing.Bitmap]::FromFile("$evidence/mumu.png")
try {
    $rect = [Drawing.Rectangle]::new(0,0,$image.Width,$image.Height)
    $data = $image.LockBits($rect,[Drawing.Imaging.ImageLockMode]::ReadOnly,[Drawing.Imaging.PixelFormat]::Format32bppArgb)
    try {
        if ($data.Stride -ne $image.Width * 4) { throw 'Unexpected MuMu screenshot stride' }
        $colors = [int[]]::new($image.Width * $image.Height)
        [Runtime.InteropServices.Marshal]::Copy($data.Scan0,$colors,0,$colors.Length)
        $visiblePixels = 0
        foreach ($pixel in $colors) {
            # PlayerActivity.glClearColor(21/255,33/255,56/255,1)
            if (($pixel -band 0xffffff) -ne 0x152138) { $visiblePixels++ }
        }
        if (!$visiblePixels) { throw 'Native player displayed only the clear color' }
    } finally { $image.UnlockBits($data) }
} finally { $image.Dispose() }
if ($lines -match 'AudioTrack v[0-9]+ cue=') { throw 'Unexpected autoplay' }
if ($baseAudio) {
    if (!($lines -match "BE5 bundled cues=$cues bytes=$($bank.Length)")) { throw 'Bundled audio not loaded' }
    $keys = @{1=($Sprites ? 'KEYCODE_3' : 'KEYCODE_SPACE')}
    if ($Game -and $null -ne $KeyboardMap) {
        $names=& "$root/tools/keyboard-map.ps1" -Names
        $table=& "$root/tools/keyboard-map.ps1" -Map $KeyboardMap -Sprites:$Sprites
        $keys.Remove(1)
        for ($i=0;$i -lt $table.Length;$i++) {
            if (!($table[$i] -band 64)) { continue }
            $code=$names[$i] -creplace '^(Key|Digit)','' -creplace '^Arrow','DPAD_' -creplace '^Numpad','NUMPAD_'
            $keys[1]='KEYCODE_'+$code.ToUpperInvariant()
            break
        }
        if (!$keys.ContainsKey(1)) { Write-Warning 'No pickup key: keyboard cue 1 not tested' }
    }
    if ($hasSecond -and !($lines -match 'BE5 active|BE4 active')) { $keys[2] = $Game ? 'KEYCODE_R' : 'KEYCODE_2' }
    foreach ($cue in $keys.Keys | Sort-Object) {
        $focus = Device shell dumpsys window | Select-String 'mCurrentFocus='
        if (!($focus -match [regex]::Escape($component))) { throw 'Target not in foreground for cue test' }
        Device shell input keyboard keyevent $keys[$cue]
        $deadline = [datetime]::UtcNow.AddSeconds(4)
        $event = "AudioTrack v[0-9]+ cue=$cue frames=[0-9]+"
        do {
            Start-Sleep -Milliseconds 250
            $lines = Device logcat -d "--pid=$processId" -s 'BlackEngine:I'
            if ($lines -match "$event head=[1-9]") { break }
        } while ([datetime]::UtcNow -lt $deadline)
        if (!($lines -match "$event gain=0") -or !($lines -match "$event head=[1-9]")) { throw "No muted AudioTrack progress for cue $cue : $lines" }
    }
}
$report = [ordered]@{
    mode = "MuMu Vulkan submission timing with two 256x256 GPU readbacks; not displayed FPS"
    game = [bool]$Game
    sprites = [bool]$Sprites
    spriteInstances = $instanceCounts
    referenceGame = [bool]$ReferenceGame
    allowStatic = [bool]$AllowStatic
    readbacks = $readbacks
    visiblePixels = $visiblePixels
    bundledSceneSha256 = $sceneHash
    bundledTriangles = $triangles
    bundledTextureSha256 = $textureHash
    bundledLayers = $depth
    bundledAudioSha256 = $audioHash
    sha256 = $sha
    installedSha256 = $installedSha
    installedSplitSha256 = $installedSplits
    device = $serial
    android = $info.android_version
    abi = Device shell getprop ro.product.cpu.abi
    package = $Package
    identity = $identity
    launchedInstalled = [bool]$Installed
    launch = $launch
    processId = $processId
    memory = @(Device shell dumpsys meminfo $Package | Where-Object { $_ -match "TOTAL PSS|TOTAL RSS|Native Heap:" })
    frames = $lines
}
$report | ConvertTo-Json | Tee-Object -FilePath "$evidence/report.json"
