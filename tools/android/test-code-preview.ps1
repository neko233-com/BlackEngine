#requires -Version 7.5
# Never installs an app. With -Build, inspect the signed comparison and control APKs.
param([switch]$Build)
$ErrorActionPreference='Stop'
$root=(Get-Item "$PSScriptRoot/../..").FullName
$id=[guid]::NewGuid().ToString('N')
$work=[IO.Directory]::CreateDirectory("$root/build/comparison-tests/$id").FullName
$dest="$root/build/android-preview/$id"
$a="$work/A"
$b="$work/B"
$player="$root/tools/player.ps1"
& "$root/tools/templates.ps1" -Action Create -ScenePreset gameplay -Id demo3d -Project $a > "$work/create.log"
Copy-Item -LiteralPath $a -Destination $b -Recurse
$opts=@{Target='android';PreviewOnly=$true;Project=$a;CompareProject=$b;OutDir=$dest}
$cases=0
function Reject([hashtable]$Changes,[string]$Reason) {
    $argsMap=$opts.Clone()
    foreach ($key in $Changes.Keys) { $argsMap[$key]=$Changes[$key] }
    $message=''
    try { & $player @argsMap | Out-Null } catch { $message=$_.Exception.Message }
    if ($message -notmatch $Reason) { throw "Expected rejection /$Reason/, got '$message'" }
    $script:cases++
}
Reject @{Target='windows'} 'CompareProject requires'
Reject @{PreviewOnly=$false} 'CompareProject requires'
Reject @{Project=''} 'CompareProject requires'
Reject @{CompareProject=''} 'CompareProject requires'
foreach ($key in 'WatchCode','VerifyInstall','AppBundle','Bundle','UpdateUrl','PublicKey','Keystore','KeyAlias','Scene','Graph','GraphicsBackend') {
    Reject @{$key=$true} "cannot combine with $key"
}
Reject @{OutDir="$work/dist"} 'Expected build/android-preview'
Reject @{} 'No gameplay source changes'
function Mutate([string]$File,[string]$Old,[string]$New,[string]$Expected) {
    $path="$b/$File"
    $original=[IO.File]::ReadAllText($path)
    if (!$original.Contains($Old)) {throw "Missing fixture in $File"}
    try {
        [IO.File]::WriteAllText($path,$original.Replace($Old,$New))
        Reject @{} $Expected
    } finally { [IO.File]::WriteAllText($path,$original) }
}
$app=(Get-Content -Raw "$a/player.settings.json"|ConvertFrom-Json).applicationId
Mutate 'player.settings.json' $app 'com.example.unrelated' 'same applicationId'
Mutate 'blackengine.project.json' 'demo3d' 'demo2d' 'same applicationId'
Mutate 'src/gameplay.wang' 'speed: int64;' 'speed: int64; extra: int64;' 'schema differs'
Mutate 'src/gameplay.wang' 'as game;' ('as game;'+[char]10+'import foreign;') 'Unsupported package'
Mutate 'wang.toml' '[dependencies]' ('[dependencies]'+[char]10+'fw = { path = "../other" }') 'explicit fw dependency'
$source="$b/src/gameplay.wang"
$code=[IO.File]::ReadAllText($source)
[IO.File]::WriteAllText($source,$code.Replace('ticks * session.speed','ticks * session.speed * 2'))
$pair=& "$PSScriptRoot/preview/read-pair.ps1" -Project $a -CompareProject $b
# The two gameplay programs share one native scene and grading pass.
$volume='{"format":"be.post/1","enabled":false,"tonemap":false,"brightness":0,"contrast":256,"saturation":128,"vignette_strength":0,"vignette_radius":0,"bloom_threshold":0,"bloom_strength":0}'
if ([IO.Path]::Exists("$a/assets/post.json") -or [IO.Path]::Exists("$b/assets/post.json")) { throw 'Expected clean template' }
try {
    [IO.File]::WriteAllText("$b/assets/post.json",$volume)
    Reject @{} 'requires matching assets/post.json'
    [IO.File]::WriteAllText("$a/assets/post.json",$volume+' ')
    Reject @{} 'requires matching assets/post.json'
} finally {
    [IO.File]::Delete("$a/assets/post.json")
    [IO.File]::Delete("$b/assets/post.json")
}
$package=& "$PSScriptRoot/preview/output.ps1" -OutDir $dest
$suffix=$id.EndsWith('0') ? '1' : '0'
$second=& "$PSScriptRoot/preview/output.ps1" -OutDir ($dest.Substring(0,$dest.Length-1)+$suffix)
if ($package -ceq $second) { throw 'Comparison output id collision' }
foreach ($argsMap in @(@{OutDir=$dest},@{Package=$package;OutDir="$work/regular"})) {
    $reason=''
    try { & "$root/tools/pack-apk.wang.ps1" @argsMap | Out-Null } catch { $reason=$_.Exception.Message }
    if ($reason -notmatch 'reserved for previews') {throw "Ordinary APK did not reject a preview collision: $reason"}
    $cases++
}
if ($package -ceq $app -or $pair.sourceA -ceq $pair.sourceB) {throw 'Expected distinct sources and isolated package'}
"Passed $cases guard cases and compatible pair. Evidence: $work"
if (!$Build) { return }

# Add a real project toolbar manifest to both inputs. Neither the registered
# command nor its editor source belongs in an ordinary or comparison player.
foreach ($project in $a,$b) {
    [void][IO.Directory]::CreateDirectory("$project/Editor")
    [IO.File]::WriteAllText("$project/Editor/toolbar.beui","BEUI1`nprivatebar`tgreen`tScene`tPrivateEditorOnlyMarker`t主场景`tleft`n")
    [IO.File]::WriteAllText("$project/Editor/Extensions.wang",'@Editor.Register fn Register() { Io.Println("PrivateEditorOnlyMarker"); }')
}
# A night launch still ships main.scene. B cannot supply even a different, valid scene.
Copy-Item -LiteralPath "$b/assets/night.scene.json" -Destination "$b/assets/main.scene" -Force
& $player @opts -AssetGroup night > "$work/comparison.log"
$report=Get-Content -Raw "$dest/comparison.json" | ConvertFrom-Json
if ($report.format -cne 'be.android-comparison/1' -or $report.package -cne $package -or $report.project -cne $app -or
    $report.schema -cne $pair.schema -or $report.sourceA -cne $pair.sourceA -or $report.sourceB -cne $pair.sourceB -or
    $report.sha256 -cne (Get-FileHash "$dest/blackengine-game.apk").Hash) {throw 'Mismatch in comparison build record'}
Reject @{} 'Choose a new Android comparison'
& $player android -Project $a -AssetGroup night -OutDir "$work/single" > "$work/single.log"

function Read-Entry($Archive,[string]$Name) {
    $entry=$Archive.GetEntry($Name)
    if (!$entry -or !$entry.Length -or $entry.Length -gt 64MB) {throw "Invalid APK entry: $Name"}
    $data=[byte[]]::new($entry.Length)
    $stream=$entry.Open()
    try { $stream.ReadExactly($data,0,$data.Length) } finally { $stream.Dispose() }
    return ,$data
}
function Inspect([string]$Dir,[bool]$Preview) {
    $zip=[IO.Compression.ZipFile]::OpenRead("$Dir/blackengine-game.apk")
    try {
        $dex=[Text.Encoding]::ASCII.GetString((Read-Entry $zip 'classes.dex'))
        if (($zip.Entries.FullName -match '(^|/)Editor/|\.(wang|beui)$') -or $dex.Contains('PrivateEditorOnlyMarker')) {
            throw 'Editor extension leaked into the player'
        }
        if ($dex.Contains('Lcom/blackengine/player/CodePreview;') -ne $Preview -or $dex.Contains('LogProbe')) {throw 'Wrong Java preview boundary'}
        $machines=@{'x86_64'=62;'arm64-v8a'=183}
        foreach ($abi in $machines.Keys) {
            $prefix="lib/$abi"
            if ([bool]$zip.GetEntry("$prefix/libbevariant.so") -ne $Preview) {throw "Wrong module count: $abi"}
            $names=@('libblackengine.so')
            if ($Preview) { $names+='libbevariant.so' }
            foreach ($name in $names) {
                $bytes=Read-Entry $zip "$prefix/$name"
                if ([Convert]::ToHexString($bytes,0,6) -cne '7F454C460201' -or [BitConverter]::ToUInt16($bytes,18) -ne $machines[$abi]) {
                    throw "Wrong ELF: $abi/$name"
                }
                $elf=[Text.Encoding]::ASCII.GetString($bytes)
                if ($elf.Contains('PrivateEditorOnlyMarker') -or $elf.Contains('BEComparisonForeign') -ne $Preview -or $elf.Contains('libbevariant.so') -ne $Preview -or
                    $elf.Contains('Java_com_blackengine_player_CodePreview_switchGame') -ne ($Preview -and $name -eq 'libblackengine.so') -or
                    $elf.Contains('BEVariant')) {throw "Wrong native preview boundary: $abi/$name"}
            }
        }
        foreach ($asset in 'main.bemesh','base.bemesh','base.betex','base.beaudio') {
            [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData((Read-Entry $zip "assets/$asset")))
        }
    } finally { $zip.Dispose() }
}
$ab=Inspect $dest $true
$single=Inspect "$work/single" $false
if ($ab[0] -eq $ab[1] -or ($ab -join ':') -cne ($single -join ':')) {throw 'Incorrect main/night or media selection'}
"Preview and ordinary APKs verified: $dest and $work/single"
