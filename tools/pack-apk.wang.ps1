#requires -Version 7.5
# Android native player. The generated Wang translation unit and JNI ABI shim
# live only in a fresh temporary directory; no web runtime participates.
[CmdletBinding()]
param(
    [string]$Entry, [string]$ModuleDirectory, [switch]$Game, [switch]$Sprites, [string]$BaseScene, [string]$BaseTexture, [string]$BaseAudio,
    [ValidatePattern('\A[A-Za-z0-9_-]+\z')][string]$Name = 'blackengine-game',
    [ValidatePattern('\A[a-zA-Z][a-zA-Z0-9_]*(\.[a-zA-Z][a-zA-Z0-9_]*)+\z')]
    [string]$Package = 'com.neko233.blackengine.game',
    [string]$Label = 'BlackEngine Game',
    [ValidateRange(1,2100000000)][int]$VersionCode = 1,
    [ValidatePattern('\A[0-9]+\.[0-9]+\.[0-9]+\z')][string]$VersionName = '0.3.0',
    [string]$OutDir,
    [switch]$AppBundle, [string]$Bundletool,
    [ValidateRange(1000,216000)][int]$MeasureFrames,
    [string]$ProbeVariantEntry,
    [string]$Sdk = $env:ANDROID_HOME,
    [string]$Ndk = $env:ANDROID_NDK_HOME,
    [string]$Jdk,
    [string]$Keystore, [string]$KeyAlias,
    [string]$UpdateUrl, [string]$PublicKey, [switch]$DevelopmentFeed, [switch]$Bundle, [string]$AssetGroup,
    [ValidateRange(240,8192)][int]$Width=1920,
    [ValidateRange(240,8192)][int]$Height=1080,
    [string]$IconDir="$PSScriptRoot/../assets/branding/default",
    [string]$MainScene,
    [string]$ComparisonEntry, [System.Collections.IDictionary]$ComparisonSources,
    [int[]]$GamepadMap, [int[]]$KeyboardMap,
    [string]$Project, [string]$PostDigest, [string]$CompareProject,
    [ValidateSet('', 'player-position')][string]$Hud='',
    [switch]$PostProbe
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/player-boundary.ps1"
foreach ($path in $Entry,$ComparisonEntry,$ProbeVariantEntry,$BaseScene,$MainScene,$BaseTexture,$BaseAudio,$PublicKey) {
    Assert-BePlayerInput $path
}
$root = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot 'wang.ps1')
Assert-BeEmbedHostRequired 'Android'
$comparison=$PSBoundParameters.ContainsKey('ComparisonEntry') -or $PSBoundParameters.ContainsKey('ComparisonSources')
if ($comparison -or $PSBoundParameters.ContainsKey('ProbeVariantEntry')) {
    $bridge = $comparison ? 'preview/comparison.hpp' : 'tests/variant.hpp'
    if (!(Test-Path -LiteralPath "$PSScriptRoot/android/$bridge" -PathType Leaf)) {
        $mode = $comparison ? 'A/B comparison' : 'variant transfer probe'
        throw "[blocked] Android $mode is unavailable in this build. Optional bridge tools/android/$bridge is missing."
    }
}
$wang = Get-Wang
if (!$Game -and $PSBoundParameters.ContainsKey('GamepadMap')) { throw 'GamepadMap requires Game' }
if (!$Game -and $PSBoundParameters.ContainsKey('KeyboardMap')) { throw 'KeyboardMap requires Game' }
$keyboardBindings=& "$PSScriptRoot/keyboard-map.ps1" -Map $KeyboardMap -Sprites:$Sprites
if ($Game -and $Project -and !$PSBoundParameters.ContainsKey('KeyboardMap')) {
    $keyboardBindings=& "$PSScriptRoot/keyboard-map.ps1" -Project $Project -Sprites:$Sprites
}
function Confirm-AndroidKeyboard {
    foreach ($source in $Project,$CompareProject) {
        if (!$source) { continue }
        $current=& "$PSScriptRoot/keyboard-map.ps1" -Project $source -Sprites:$Sprites
        if (($keyboardBindings -join ',') -cne ($current -join ',')) { throw 'Android keyboard bindings changed. Rebuild the player.' }
    }
}
$padBindings = & "$PSScriptRoot/gamepad-map.ps1" -Map $GamepadMap
if ($Bundletool -and !$AppBundle) { throw 'Bundletool requires -AppBundle' }
if ($AppBundle -and ($MeasureFrames -or $DevelopmentFeed)) { throw 'AppBundle cannot contain probes or a development feed' }
if ([string]::IsNullOrWhiteSpace($Label) -or $Label.Length -gt 80 -or $Label -match '[\p{Cc}\p{Zl}\p{Zp}]') {
    throw 'Invalid Android label'
}
[void][Xml.XmlConvert]::VerifyXmlChars($Label)
if ($Sprites -and (!$Game -or !$BaseTexture)) { throw 'Sprites requires Game and a BTX1 atlas' }
if ($Hud -and (!$Game -or $Sprites)) { throw 'Player-position HUD requires 3D project gameplay' }
if ($Game -and (!$Entry -or !$BaseScene)) { throw 'Game requires the project AOT entry and BaseScene' }
$gameAbi = @{}
if (($PSBoundParameters.ContainsKey('CompareProject') -and (!$comparison -or !$Project -or !$CompareProject)) -or
    ($comparison -and $Project -and !$CompareProject)) {
    throw 'Android comparison Post Processing requires both -Project and -CompareProject'
}
function Read-AndroidPost([ref]$Digest) {
    $volume=& "$PSScriptRoot/read-post-settings.ps1" -Project $Project -Digest $Digest
    if ($CompareProject) {
        $other=$null
        $null=& "$PSScriptRoot/read-post-settings.ps1" -Project $CompareProject -Digest ([ref]$other)
        if ($Digest.Value -cne $other) { throw 'Android comparison requires matching Post Processing settings' }
    }
    return $volume
}
$postStart=$null
$postVolume=$null
if ($PSBoundParameters.ContainsKey('Project') -or $PSBoundParameters.ContainsKey('PostDigest')) {
    if (!$Game -or !$Project) { throw 'Android Post Processing requires -Game and -Project' }
    Confirm-AndroidKeyboard
    $postVolume=Read-AndroidPost ([ref]$postStart)
    if ($PSBoundParameters.ContainsKey('PostDigest') -and $PostDigest -cne [string]$postStart) {
        throw 'Post Processing changed during staging. Rebuild the player.'
    }
}
$postEnabled=$null -ne $postVolume -and $postVolume.enabled
function Confirm-AndroidPost {
    Confirm-AndroidKeyboard
    if (!$Project) { return }
    $end=$null
    $null=Read-AndroidPost ([ref]$end)
    if ($end -cne $postStart) { throw 'Post Processing changed during build. Rebuild the player.' }
}
if ($PostProbe) {
    if (!$Project -or !$OutDir -or $AppBundle -or $MeasureFrames -or $comparison -or $ProbeVariantEntry -or
        $DevelopmentFeed -or $UpdateUrl -or $PublicKey -or $Bundle -or $Keystore -or $KeyAlias -or
        $Package -cnotmatch '\Acom\.neko233\.postprobe\.p[a-f0-9]{24}\z') {
        throw 'Post probe requires an isolated offline test APK and development signing'
    }
}
if ($comparison) {
    if (!$ComparisonEntry -or !$ComparisonSources -or !$Game -or !$OutDir -or $MeasureFrames -or $AppBundle -or
        $DevelopmentFeed -or $UpdateUrl -or $PublicKey -or $Bundle -or $Keystore -or $KeyAlias -or
        $PSBoundParameters.ContainsKey('ProbeVariantEntry') -or $Name -cne 'blackengine-game' -or
        $Label -cne 'BlackEngine A/B Preview') {
        throw 'Android comparison requires a separate offline development APK'
    }
    $expectedPackage=& "$PSScriptRoot/android/preview/output.ps1" -OutDir $OutDir
    if (!$ComparisonSources.applicationId -or $Package -cne $expectedPackage -or $Package -ceq $ComparisonSources.applicationId -or
        $ComparisonSources.template -cne ($Sprites ? 'demo2d' : 'demo3d')) {
        throw 'Unexpected Android comparison identity or presentation'
    }
}
if ($PSBoundParameters.ContainsKey('ProbeVariantEntry')) {
    if (!$ProbeVariantEntry -or !$Game -or !$OutDir -or $MeasureFrames -or $AppBundle -or
        $DevelopmentFeed -or $UpdateUrl -or $PublicKey -or $Bundle -or $Keystore -or $KeyAlias -or
        $Package -cnotmatch '\Acom\.neko233\.variantprobe\.p[a-f0-9]{24}\z') {
        throw 'Variant transfer requires an isolated offline test APK and development signing'
    }
    $relative = [IO.Path]::GetRelativePath($root,[IO.Path]::GetFullPath($OutDir)).Replace('\','/')
    if ($relative -cnotmatch '\Abuild/android-variant/[a-f0-9]{32}/demo[23]d\z') { throw 'Unexpected variant probe output directory' }
}
$variantEntry=if ($comparison) { $ComparisonEntry } else { $ProbeVariantEntry }
if ($variantEntry) {
    function Scan-Stage([string]$Unit) {
        $src=Split-Path -Parent $Unit
        & "$PSScriptRoot/reload-schema.ps1" -Source "$src/project" -PackageRoot (Split-Path -Parent $src)
    }
    $primary=Scan-Stage $Entry
    $alternate=Scan-Stage $variantEntry
    if ($comparison -and ($primary.Digest -cne $ComparisonSources.sourceA -or $alternate.Digest -cne $ComparisonSources.sourceB -or
        $primary.Schema -cne $ComparisonSources.schema)) { throw 'Android comparison sources changed during staging' }
    if ($primary.Schema -cne $alternate.Schema -or $primary.Digest -ceq $alternate.Digest) {
        throw 'Expected different Wang sources and matching state schemas'
    }
    $gameAbi = @{HotSchema=$primary.Schema}
}
if ($MeasureFrames) {
    if (!$Game -or $DevelopmentFeed -or $UpdateUrl -or $PublicKey -or $Keystore -or $Bundle -or !$OutDir -or
        $Package -cnotmatch '\Acom\.neko233\.frameprobe\.p[a-f0-9]{24}\z') {
        throw 'Frame measurement requires a dedicated offline probe package and development signing'
    }
    $relative = [IO.Path]::GetRelativePath($root,[IO.Path]::GetFullPath($OutDir)).Replace('\','/')
    if ($relative -cnotmatch '\Abuild/android-frames/[a-f0-9]{32}/demo[23]d\z') { throw 'Unexpected probe output directory' }
}
if (!$Entry) { $Entry = Join-Path $root 'src/PlayerGeometry.wang' }
if (!$OutDir) { $OutDir = Join-Path $root 'dist' }
$OutDir=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutDir)
if ($PostProbe) {
    $relative = [IO.Path]::GetRelativePath($root,$OutDir).Replace('\','/')
    if ($relative -cnotmatch '\Abuild/android-post/[a-f0-9]{32}/demo[23]d/(off|on|missing)\z') {
        throw 'Unexpected post probe output directory'
    }
    $current=$root
    foreach ($part in $relative.Split('/')) {
        $current=Join-Path $current $part
        if ([IO.Path]::Exists($current) -and
            (![IO.Directory]::Exists($current) -or ([IO.File]::GetAttributes($current) -band [IO.FileAttributes]::ReparsePoint))) {
            throw 'Unexpected file or link in post probe output path'
        }
    }
}
if (!$comparison -and ($Package -match '^com\.neko233\.codepreview\.' -or
    [IO.Path]::GetRelativePath($root,$OutDir).Replace('\','/') -match '^build/android-preview(/|$)' -or
    [IO.File]::Exists("$OutDir/comparison.json"))) {
    throw 'Android comparison identity and output are reserved for previews'
}
if ($BaseAudio) {
    $audioFile = Get-Item -LiteralPath $BaseAudio
    if ($audioFile.Extension -ne '.beaudio' -or $audioFile.Length -gt 6291456) { throw 'Invalid base audio' }
    $bank = [IO.File]::ReadAllBytes($audioFile.FullName)
    & "$PSScriptRoot/update-player.ps1" -Audio -ValidatePayload $bank
}
if ($BaseTexture) {
    $asset = Get-Item -LiteralPath $BaseTexture
    if ($asset.Extension -ne '.betex' -or $asset.Length -gt 16777228) { throw 'Invalid base texture' }
    $pixels = [IO.File]::ReadAllBytes($asset.FullName)
    if ($Sprites -and ($pixels.Length -ne 1048588 -or $pixels[3] -ne 49 -or
        [BitConverter]::ToUInt32($pixels,4) -ne 512 -or [BitConverter]::ToUInt32($pixels,8) -ne 512)) {
        throw 'Sprite atlas must be BTX1 512x512'
    }
    $textureDepth = 0
    & "$PSScriptRoot/update-player.ps1" -Texture -ValidatePayload $pixels -LayerCount ([ref]$textureDepth)
}
# A non-default group remains the startup scene. The separately cooked
# project main mesh is an asset only; never use it to mask an invalid base.
$mainData = $null
if ($PSBoundParameters.ContainsKey('MainScene')) {
    $mainData = & "$PSScriptRoot/read-main-mesh.ps1" -BaseScene $BaseScene -MainScene $MainScene
}
$sceneLength = 0
$sceneHash = ''
if ($PSBoundParameters.ContainsKey('BaseScene')) {
    if (![IO.Path]::IsPathFullyQualified($BaseScene)) { throw 'BaseScene requires an absolute .bemesh file' }
    $asset = Get-Item -LiteralPath $BaseScene
    if ($asset.PSIsContainer -or $asset.Extension -ne '.bemesh' -or $asset.Length -lt 216 -or $asset.Length -gt 8650836) {
        throw 'Invalid base scene'
    }
    $sceneData = [IO.File]::ReadAllBytes($asset.FullName)
    $needed = 0
    $single = !$Bundle -and ($DevelopmentFeed -or [bool]$UpdateUrl)
    & "$PSScriptRoot/update-player.ps1" -Scene -ValidatePayload $sceneData -Independent:$single -LayerCount ([ref]$needed)
    if ($needed -gt ($BaseTexture ? $textureDepth : 1)) { throw 'Missing material layer in base scene' }
    $sceneLength = $sceneData.Length
    $sceneHash = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($sceneData)).ToLowerInvariant()
}
if ($Game -and !$DevelopmentFeed) {
    # Never let direct use of the project packer fall through to the shared engine demo.
    $null = & "$PSScriptRoot/player-identity.ps1" -Identity ([ordered]@{
        applicationId=$Package; title=$Label; version=$VersionName; build=$VersionCode
    })
}
if ([bool]$Keystore -ne [bool]$KeyAlias) { throw 'Supply both -Keystore and -KeyAlias for release signing' }
if ($AssetGroup -and (!$Bundle -or $AssetGroup -cnotmatch '\A[a-z][a-z0-9_-]{0,31}\z')) {
    throw 'AssetGroup requires -Bundle and a canonical lowercase graph ID'
}
if ($Bundle -and !$DevelopmentFeed -and (!$PublicKey -or !$UpdateUrl)) { throw 'Bundle requires -PublicKey and -UpdateUrl' }
if ($DevelopmentFeed) {
    if ($Keystore -or $UpdateUrl -or !$PublicKey) { throw 'DevelopmentFeed requires only -PublicKey, never a release keystore or network URL' }
    $Package += '.dev'
    $Name += '-dev'
} elseif ([bool]$UpdateUrl -ne [bool]$PublicKey) { throw 'Supply both -UpdateUrl and -PublicKey for signed BE1/BE2/BE3 updates' }
$permission = ''
$networkPolicy = ''
$networkAttribute = ''
$key = ''
if ($UpdateUrl) {
    . "$PSScriptRoot/android/build-tooling/transport.ps1"
    $endpoint = Resolve-AndroidFeed $UpdateUrl
    $UpdateUrl = $endpoint.Address
    $networkPolicy = $endpoint.Policy
    if ($networkPolicy) {
        Write-Warning 'HTTP update transport is not confidential. Signatures remain mandatory. Prefer HTTPS.'
        $networkAttribute = 'android:networkSecurityConfig="@xml/be_network"'
    }
    $permission = '<uses-permission android:name="android.permission.INTERNET"/>'
}
if ($PublicKey) {
    $bytes = [IO.File]::ReadAllBytes((Resolve-Path -LiteralPath $PublicKey).Path)
    $ec = [Security.Cryptography.ECDsa]::Create()
    try {
        $read = 0
        $ec.ImportSubjectPublicKeyInfo($bytes, [ref]$read)
        if ($read -ne $bytes.Length -or $ec.ExportParameters($false).Curve.Oid.Value -ne '1.2.840.10045.3.1.7') {
            throw 'PublicKey must be a P-256 SPKI DER file'
        }
    } finally { $ec.Dispose() }
    $key = [Convert]::ToBase64String($bytes)
}

# Prefer explicit SDK paths; Unity Hub also ships standalone Google build tools.
$embedded = Get-ChildItem "$env:ProgramFiles/Unity/Hub/Editor/*/Editor/Data/PlaybackEngines/AndroidPlayer" -Directory -ErrorAction SilentlyContinue |
    Sort-Object FullName -Descending | Select-Object -First 1 -ExpandProperty FullName
if (!$Sdk) {
    $Sdk = $env:ANDROID_SDK_ROOT
    if (!$Sdk -and (Test-Path "$env:LOCALAPPDATA/Android/Sdk/build-tools")) { $Sdk = "$env:LOCALAPPDATA/Android/Sdk" }
    if (!$Sdk -and $embedded) { $Sdk = "$embedded/SDK" }
}
if (!$Ndk) {
    $Ndk = Get-ChildItem "$Sdk/ndk" -Directory -ErrorAction SilentlyContinue | Sort-Object {[version]$_.Name} -Descending |
        Select-Object -First 1 -ExpandProperty FullName
    if (!$Ndk -and $embedded) { $Ndk = "$embedded/NDK" }
}
if (!$Jdk) { $Jdk = if ($embedded) { "$embedded/OpenJDK" } else { $env:JAVA_HOME } }
if ($AppBundle) {
    . "$PSScriptRoot/android/build-tooling/bundle.ps1"
    $Bundletool = Resolve-Bundletool $Bundletool $embedded
    if ($KeyAlias -match '^[-@]' -or ($Keystore -and !(Test-Path -LiteralPath $Keystore -PathType Leaf))) {
        throw 'Invalid bundle signing key or alias'
    }
}
$clang = "$Ndk/toolchains/llvm/prebuilt/windows-x86_64/bin/clang++.exe"
$java = "$Jdk/bin/java.exe"
$javac = "$Jdk/bin/javac.exe"
$bt = Get-ChildItem "$Sdk/build-tools" -Directory | Where-Object Name -Match '^\d+\.\d+\.\d+$' |
    Where-Object { [version]$_.Name -ge [version]'35.0.0' } | Sort-Object {[version]$_.Name} -Descending |
    Select-Object -First 1 -ExpandProperty FullName
$platform = Get-ChildItem "$Sdk/platforms" -Directory | Where-Object Name -Match '^android-\d+$' |
    Where-Object { [int]$_.Name.Substring(8) -ge 35 } | Sort-Object {[int]$_.Name.Substring(8)} -Descending |
    Select-Object -First 1 -ExpandProperty FullName
$androidJar = "$platform/android.jar"
foreach ($tool in @($clang,$java,$javac,$androidJar,"$bt/aapt2.exe","$bt/zipalign.exe","$bt/lib/d8.jar","$bt/lib/apksigner.jar")) {
    if (!(Test-Path -LiteralPath $tool -PathType Leaf)) { throw "Missing Android tool $tool (require JDK 17+, platform and build-tools 35+, NDK r27+)" }
}

function Invoke-Tool([string]$exe, [string[]]$params) {
    & $exe @params
    if ($LASTEXITCODE) { throw "$exe failed ($LASTEXITCODE)" }
}

# A stable per-user development certificate, protected at rest with Windows DPAPI.
# Production signing goes through apksigner's own interactive keystore prompt.
function New-DevelopmentSignature([string]$dir) {
    Write-Warning 'Development certificate only. For distribution supply -Keystore and -KeyAlias.'
    $store = Join-Path $env:LOCALAPPDATA 'BlackEngine'
    [IO.Directory]::CreateDirectory($store) | Out-Null
    $path = Join-Path $store 'android-development.dpapi'
    $scope = [Security.Cryptography.DataProtectionScope]::CurrentUser
    if (!(Test-Path -LiteralPath $path)) {
        $rsa = [Security.Cryptography.RSA]::Create(3072)
        $request = [Security.Cryptography.X509Certificates.CertificateRequest]::new(
            'CN=BlackEngine Development', $rsa, [Security.Cryptography.HashAlgorithmName]::SHA256,
            [Security.Cryptography.RSASignaturePadding]::Pkcs1)
        $now = [DateTimeOffset]::UtcNow
        $cert = $request.CreateSelfSigned($now.AddDays(-1), $now.AddYears(10))
        try {
            $raw = $cert.Export([Security.Cryptography.X509Certificates.X509ContentType]::Pkcs12)
            $file = [IO.File]::Open($path, [IO.FileMode]::CreateNew)
            try { $file.Write([Security.Cryptography.ProtectedData]::Protect($raw, $null, $scope)) }
            finally { $file.Dispose() }
        } finally { $cert.Dispose(); $rsa.Dispose() }
    }
    $raw = [Security.Cryptography.ProtectedData]::Unprotect([IO.File]::ReadAllBytes($path), $null, $scope)
    $flags = [Security.Cryptography.X509Certificates.X509KeyStorageFlags]'Exportable,EphemeralKeySet'
    $cert = [Security.Cryptography.X509Certificates.X509Certificate2]::new($raw, [string]::Empty, $flags)
    $rsa = [Security.Cryptography.X509Certificates.RSACertificateExtensions]::GetRSAPrivateKey($cert)
    try {
        [IO.File]::WriteAllBytes("$dir/dev.pk8", $rsa.ExportPkcs8PrivateKey())
        [IO.File]::WriteAllBytes("$dir/dev.cer", $cert.RawData)
    } finally { $rsa.Dispose(); $cert.Dispose() }
}

$run = New-BeRunCache
try {
    $work = [IO.Directory]::CreateDirectory((Join-Path $run.FullName 'android')).FullName
    Assert-BeEmbedHostRequired 'Android'
    $aot = @(Get-ChildItem -LiteralPath $work -Filter '*.cpp')
    if ($aot.Count -ne 1 -or
        !(Select-String -LiteralPath $aot[0].FullName -SimpleMatch 'static WValue fn_m0__player_geometry(' -Quiet) -or
        !(Select-String -LiteralPath $aot[0].FullName -SimpleMatch 'static WValue fn_m0__player_step(' -Quiet)) {
        throw 'Expected Wang AOT player_geometry, player_yaw and player_step (see src/PlayerGeometry.wang)'
    }
    if ($Game) {
        & "$PSScriptRoot/emit-game.ps1" -Unit $aot[0].FullName @gameAbi
        if (!(Select-String -LiteralPath $aot[0].FullName -SimpleMatch 'BE_PROJECT_GAME 1' -Quiet)) {
            throw 'Missing Wang game ABI'
        }
    }
    if ($Game -and $Sprites.IsPresent -ne (Select-String -LiteralPath $aot[0].FullName -SimpleMatch '#define BE_PROJECT_SPRITES 1' -Quiet)) {
        throw 'Sprite rendering mode and project ABI disagree'
    }
    $particles = $Game -and (Select-String -LiteralPath $aot[0].FullName -SimpleMatch 'static WValue fn_m0__project_vfx_create(' -Quiet)
    if ($particles) {
        & "$PSScriptRoot/emit-mobile-particles.ps1" -Unit $aot[0].FullName
    }
    # Generated ABI adapter only. No scene, simulation or rendering logic here.
    $shim = @"
#include <jni.h>
#include "$($aot[0].Name)"
extern "C" JNIEXPORT void JNICALL
Java_com_blackengine_player_PlayerActivity_initialize(JNIEnv* env, jclass) {
    try {
        static std::once_flag registered;
        std::call_once(registered, []() {
            w_register_interfaces();
            w_register_readonly_fields();
        });
        w_init_globals();
    } catch (const std::exception& e) {
        env->ThrowNew(env->FindClass("java/lang/IllegalStateException"), e.what());
    }
}

#if BE_PROJECT_SPRITES
extern "C" JNIEXPORT jint JNICALL
Java_com_blackengine_player_PlayerGame_sprites(JNIEnv* env, jclass, jlong game,
        jint width, jint height, jobject output) {
    if (!game || !output || env->GetDirectBufferCapacity(output) != 8192 * sizeof(float)) return -1;
    auto* data = static_cast<float*>(env->GetDirectBufferAddress(output));
    return data ? BEGameSprites(reinterpret_cast<void*>(game), width, height, data) : -1;
}
#endif

#if BE_PROJECT_GAME
extern "C" JNIEXPORT jboolean JNICALL
Java_com_blackengine_player_PlayerGame_setSpeed(JNIEnv*, jclass, jlong game, jint speed) {
    return BEGameSpeed(reinterpret_cast<void*>(game), speed) == 1 ? JNI_TRUE : JNI_FALSE;
}
extern "C" JNIEXPORT jlong JNICALL
Java_com_blackengine_player_PlayerGame_create(JNIEnv* env, jclass) {
    return reinterpret_cast<jlong>(BEGameCreate());
}
extern "C" JNIEXPORT void JNICALL
Java_com_blackengine_player_PlayerGame_destroy(JNIEnv*, jclass, jlong game) {
    BEGameDestroy(reinterpret_cast<void*>(game));
}
extern "C" JNIEXPORT void JNICALL
Java_com_blackengine_player_PlayerGame_sample(JNIEnv* env, jclass, jlong game, jint ticks,
        jint buttons, jfloatArray output) {
    float values[68] = {};
    if (!game || !output || env->GetArrayLength(output) != 68 ||
        BEGameFrame(reinterpret_cast<void*>(game), ticks, buttons, values) != 1) {
        env->ThrowNew(env->FindClass("java/lang/IllegalStateException"), "Wang BEGameFrame failed");
        return;
    }
    for (float value : values) {
        if (!std::isfinite(value)) {
            env->ThrowNew(env->FindClass("java/lang/IllegalStateException"), "Invalid Wang game pose");
            return;
        }
    }
    env->SetFloatArrayRegion(output, 0, 68, values);
}
#endif

extern "C" JNIEXPORT jfloatArray JNICALL
Java_com_blackengine_player_PlayerActivity_geometry(JNIEnv* env, jclass) {
    try {
        auto result = fn_m0__player_geometry({});
        if (!result.arr || result.arr->size() > INT32_MAX)
            throw std::runtime_error("player_geometry: expected float list");
        std::vector<jfloat> values;
        values.reserve(result.arr->size());
        for (const auto& value : *result.arr) {
            if (!value.is_number() || !std::isfinite(static_cast<float>(value.number())))
                throw std::runtime_error("player_geometry: invalid float");
            values.push_back(value.number());
        }
        jfloatArray out = env->NewFloatArray(values.size());
        if (out) env->SetFloatArrayRegion(out, 0, values.size(), values.data());
        return out;
    } catch (const std::exception& e) {
        env->ThrowNew(env->FindClass("java/lang/IllegalStateException"), e.what());
        return nullptr;
    }
}

extern "C" JNIEXPORT jlong JNICALL
Java_com_blackengine_player_PlayerActivity_step(JNIEnv* env, jclass, jlong cursor, jlong ticks,
        jlong event, jlong after, jlong next, jlong primary, jlong secondary, jlong speed) {
    try {
        auto value = fn_m0__player_step({WValue::integer(cursor), WValue::integer(ticks),
            WValue::integer(event), WValue::integer(after), WValue::integer(next),
            WValue::integer(primary), WValue::integer(secondary), WValue::integer(speed)});
        if (value.kind != WValue::Kind::Int)
            throw std::runtime_error("player_step: expected integer");
        return value.i;
    } catch (const std::exception& e) {
        env->ThrowNew(env->FindClass("java/lang/IllegalStateException"), e.what());
        return 0;
    }
}

extern "C" JNIEXPORT jfloat JNICALL
Java_com_blackengine_player_PlayerActivity_yaw(JNIEnv* env, jclass, jlong elapsed) {
    try {
        auto value = fn_m0__player_yaw({WValue::integer(elapsed)});
        if (!value.is_number() || !std::isfinite(static_cast<float>(value.number())))
            throw std::runtime_error("player_yaw: invalid angle");
        return value.number();
    } catch (const std::exception& e) {
        env->ThrowNew(env->FindClass("java/lang/IllegalStateException"), e.what());
        return 0;
    }
}
"@
    if ($variantEntry) {
        $alternateDir = [IO.Directory]::CreateDirectory("$work/variant").FullName
        Assert-BeEmbedHostRequired 'Android'
        $alt = @(Get-ChildItem -LiteralPath $alternateDir -Filter '*.cpp')
        if ($alt.Count -ne 1) { throw 'Expected one alternate unit' }
        & "$PSScriptRoot/emit-game.ps1" -Unit $alt[0].FullName @gameAbi
        if ($Sprites.IsPresent -ne (Select-String -LiteralPath $alt[0].FullName -SimpleMatch '#define BE_PROJECT_SPRITES 1' -Quiet)) {
            throw 'Alternate Wang profile mismatch'
        }
        Copy-Item -LiteralPath "$PSScriptRoot/android/$bridge" -Destination "$work/variant.hpp"
        $include = '#include "' + $aot[0].Name + '"'
        $shim = $shim.Replace($include,$include + [char]10 + '#include "variant.hpp"')
        $variantGlue = "$alternateDir/probe.cpp"
        [IO.File]::WriteAllLines($variantGlue,@(('#include "' + $alt[0].Name + '"'),'#include "../variant.hpp"'))
    }
    if ($particles) {
        $shim += @'

extern "C" JNIEXPORT jint JNICALL
Java_com_blackengine_player_ParticleBatch_mode(JNIEnv*,jclass) {
    return BEParticlesMode();
}
extern "C" JNIEXPORT jlong JNICALL
Java_com_blackengine_player_ParticleBatch_create(JNIEnv*,jclass) {
    return reinterpret_cast<jlong>(BEParticlesCreate());
}
extern "C" JNIEXPORT jlong JNICALL
Java_com_blackengine_player_ParticleBatch_candidate(JNIEnv* env,jclass,jlong fx,jintArray settings) {
    if (!fx) return 0;
    int32_t values[10];
    if (settings) {
        if (env->GetArrayLength(settings)!=10) return 0;
        env->GetIntArrayRegion(settings,0,10,values);
        if (env->ExceptionCheck()) return 0;
    }
    return reinterpret_cast<jlong>(BEParticlesCandidate(reinterpret_cast<void*>(fx),settings ? values : nullptr));
}
extern "C" JNIEXPORT jint JNICALL
Java_com_blackengine_player_ParticleBatch_space(JNIEnv*,jclass,jlong fx) {
    return BEParticlesSpace(reinterpret_cast<void*>(fx));
}
extern "C" JNIEXPORT void JNICALL
Java_com_blackengine_player_ParticleBatch_destroy(JNIEnv*,jclass,jlong fx) {
    BEParticlesDestroy(reinterpret_cast<void*>(fx));
}
extern "C" JNIEXPORT jboolean JNICALL
Java_com_blackengine_player_ParticleBatch_advance(JNIEnv*,jclass,jlong fx,jint ticks,jint buttons,jint speed,jfloat frame) {
    return BEParticlesAdvance(reinterpret_cast<void*>(fx),ticks,buttons,speed,frame)==1 ? JNI_TRUE : JNI_FALSE;
}
extern "C" JNIEXPORT jint JNICALL
Java_com_blackengine_player_ParticleBatch_draw(JNIEnv* env,jclass,jlong fx,jfloatArray vp,
        jint width,jint height,jfloat yaw,jobject output) {
    if (!fx || !vp || env->GetArrayLength(vp)!=16 || !output ||
        env->GetDirectBufferCapacity(output)!=32768*sizeof(float)) return -1;
    auto* stream=static_cast<float*>(env->GetDirectBufferAddress(output));
    if (!stream || reinterpret_cast<uintptr_t>(stream)%alignof(float)) return -1;
    float camera[16];
    env->GetFloatArrayRegion(vp,0,16,camera);
    if (env->ExceptionCheck()) return -1;
    return BEParticlesDraw(reinterpret_cast<void*>(fx),camera,width,height,yaw,stream);
}
extern "C" JNIEXPORT jlong JNICALL
Java_com_blackengine_player_ParticleBatch_tick(JNIEnv*,jclass,jlong fx) {
    return BEParticlesTick(reinterpret_cast<void*>(fx));
}
extern "C" JNIEXPORT jlong JNICALL
Java_com_blackengine_player_ParticleBatch_hash(JNIEnv*,jclass,jlong fx) {
    return BEParticlesHash(reinterpret_cast<void*>(fx));
}
'@
    }
    [IO.File]::WriteAllText("$work/android-player.cpp", $shim)
    $abis = @{ 'x86_64' = 'x86_64'; 'arm64-v8a' = 'aarch64' }
    foreach ($abi in $abis.Keys) {
        $folder = "$work/lib/$abi"
        [IO.Directory]::CreateDirectory($folder) | Out-Null
        $cc = @("--target=$($abis[$abi])-linux-android26", '-std=c++17', '-Os', '-DNDEBUG',
            '-fPIC', '-shared', '-static-libstdc++', '-fvisibility=hidden', '-ffunction-sections', '-fdata-sections',
            '-Wl,--gc-sections,--exclude-libs,ALL,-z,defs,-z,relro,-z,now,-z,max-page-size=16384')
        $extra = @()
        if ($variantEntry) {
            Invoke-Tool $clang ($cc + @('-DBE_PROBE_FOREIGN','-Wl,-soname,libbevariant.so','-s',$variantGlue,'-o',"$folder/libbevariant.so"))
            $extra = @("-L$folder",'-lbevariant','-llog')
        }
        Invoke-Tool $clang ($cc + @('-Wl,-soname,libblackengine.so', '-s', "$work/android-player.cpp", '-o', "$folder/libblackengine.so") + $extra)
    }

    $orientation = if ($Height -gt $Width) { 'sensorPortrait' } else { 'sensorLandscape' }
    $icons = @{mdpi=48;hdpi=72;xhdpi=96;xxhdpi=144;xxxhdpi=192}
    foreach ($density in $icons.Keys) {
        $mip = [IO.Directory]::CreateDirectory("$work/res/mipmap-$density").FullName
        Assert-BePlayerInput "$IconDir/icon-$($icons[$density]).png"
        Copy-Item -LiteralPath "$IconDir/icon-$($icons[$density]).png" -Destination "$mip/ic_launcher.png"
    }
    # Android resource quoting and XML escaping are separate layers. In particular,
    # never interpret a title beginning with @ or ? as a resource/theme reference.
    $values = [IO.Directory]::CreateDirectory("$work/res/values").FullName
    $escaped = [Security.SecurityElement]::Escape($Label.Replace('\','\\').Replace('"','\"'))
    $strings = '<resources><string name="app_name" formatted="false">"' + $escaped + '"</string></resources>'
    [IO.File]::WriteAllText("$values/strings.xml", $strings)
    if ($networkPolicy) {
        [void][IO.Directory]::CreateDirectory("$work/res/xml")
        [IO.File]::WriteAllText("$work/res/xml/be_network.xml",$networkPolicy)
    }
    Invoke-Tool "$bt/aapt2.exe" @('compile','--no-crunch','--dir',"$work/res",'-o',"$work/icons.zip")
    $manifest = @"
<manifest xmlns:android="http://schemas.android.com/apk/res/android" package="$Package"
    android:versionCode="$VersionCode" android:versionName="$VersionName">
    <uses-sdk android:minSdkVersion="26" android:targetSdkVersion="35"/>
    <uses-feature android:glEsVersion="0x00030000" android:required="true"/>
    $permission
    <application android:label="@string/app_name"
        android:icon="@mipmap/ic_launcher" android:roundIcon="@mipmap/ic_launcher"
        android:theme="@android:style/Theme.Material.NoActionBar.Fullscreen"
        android:allowBackup="false" android:extractNativeLibs="false" android:usesCleartextTraffic="false" $networkAttribute>
        <activity android:name="com.blackengine.player.PlayerActivity" android:exported="true"
            android:screenOrientation="$orientation" android:configChanges="orientation|screenSize|keyboardHidden">
            <intent-filter>
                <action android:name="android.intent.action.MAIN"/>
                <category android:name="android.intent.category.LAUNCHER"/>
            </intent-filter>
        </activity>
    </application>
</manifest>
"@
    if ($MeasureFrames) {
        $manifest = $manifest.Replace("com.blackengine.player.PlayerActivity","com.blackengine.player.FrameActivity")
    }
    [IO.File]::WriteAllText("$work/AndroidManifest.xml", $manifest)
    # Resolve after the .dev suffix; engine-only examples use the original unscoped protocol.
    $scopeId = $Game ? $Package : ''
    $positionHud = ($Hud -ceq 'player-position').ToString().ToLowerInvariant()
    $config = "package com.blackengine.player; final class PlayerConfig { static final String APPLICATION_ID = `"$scopeId`"; static final boolean SPRITES = $($Sprites.IsPresent.ToString().ToLowerInvariant()); static final boolean GAME = $($Game.IsPresent.ToString().ToLowerInvariant()); static final boolean PLAYER_POSITION_HUD = $positionHud; static final int SCENE_BYTES = $sceneLength; static final String SCENE_HASH = `"$sceneHash`"; static final boolean BUNDLE_MODE = $($Bundle.IsPresent.ToString().ToLowerInvariant()), HAS_AUDIO = $(([bool]$BaseAudio).ToString().ToLowerInvariant()), BUNDLED = $(([bool]$BaseTexture).ToString().ToLowerInvariant()), DEVELOPMENT = $($DevelopmentFeed.IsPresent.ToString().ToLowerInvariant()); static final String ASSET_GROUP = `"$AssetGroup`", URL = `"$UpdateUrl`", KEY = `"$key`"; }"
    if ($MeasureFrames) {
        $config = $config.Replace("final class PlayerConfig {","final class PlayerConfig { static final int MEASURE_FRAMES=$MeasureFrames;")
    }
    $config = $config.Replace("final class PlayerConfig {","final class PlayerConfig { static final boolean PARTICLES=$($particles.ToString().ToLowerInvariant());")
    $config = $config.Replace("final class PlayerConfig {","final class PlayerConfig { static final boolean POST=$($postEnabled.ToString().ToLowerInvariant());")
    $config = $config.Replace("final class PlayerConfig {","final class PlayerConfig { static final int[] GAMEPAD_MAP = {$($padBindings -join ',')};")
    $config = $config.Replace("final class PlayerConfig {","final class PlayerConfig { static final int[] KEYBOARD_MAP = {$($keyboardBindings -join ',')};")
    [IO.File]::WriteAllText("$work/PlayerConfig.java", $config)
    Invoke-Tool "$bt/aapt2.exe" @('link','-I',$androidJar,'-A',"$PSScriptRoot/android/shaders",'--manifest',"$work/AndroidManifest.xml",'-o',"$work/raw.apk","$work/icons.zip")
    $badging = & "$bt/aapt2.exe" dump badging "$work/raw.apk"
    if ($LASTEXITCODE -or !$badging[0].StartsWith("package: name='$Package' versionCode='$VersionCode' versionName='$VersionName' ", [StringComparison]::Ordinal)) {
        throw 'AAPT2 compiled a different Android package or version'
    }
    $sources = @(Get-ChildItem -LiteralPath "$PSScriptRoot/android" -Filter '*.java' -File | ForEach-Object FullName)
    if ($PostProbe) {
        $sources=@($sources | Where-Object { [IO.Path]::GetFileName($_) -ne 'PlayerActivity.java' }) +
            @(& "$PSScriptRoot/android/build-tooling/prepare-post-probe.ps1" -Work $work)
    }
    if ($comparison) {
        $sources=@($sources | Where-Object { [IO.Path]::GetFileName($_) -notin 'PlayerActivity.java','PlayerGame.java' }) +
            @(& "$PSScriptRoot/android/preview/prepare-java.ps1" -Work $work)
    }
    if ($ProbeVariantEntry) {
        # Only the temporary, offline variant probe runs destructive boundary tests in its own sandbox.
        $activity = (Get-Item "$PSScriptRoot/android/PlayerActivity.java").FullName
        $probe = [IO.File]::ReadAllText($activity).Replace('PlayerLog.start(this);',
            'PlayerLog.start(this); LogProbe.start(getNoBackupFilesDir());')
        [IO.File]::WriteAllText("$work/PlayerActivity.java",$probe)
        $sources = @($sources | Where-Object { $_ -ne $activity }) +
            @("$work/PlayerActivity.java","$PSScriptRoot/android/tests/LogProbe.java","$PSScriptRoot/android/tests/RollingLogTest.java")
    }
    if ($MeasureFrames) {
        # Enable a package-local subclass only in the temporary probe compilation.
        # The ordinary APK never compiles FrameActivity or carries a timing switch.
        $activity = (Get-Item "$PSScriptRoot/android/PlayerActivity.java").FullName
        $original = [IO.File]::ReadAllText($activity)
        $probe = $original.Replace("public final class PlayerActivity", "public class PlayerActivity").
            Replace("private final PlayerGame game =", "final PlayerGame game =")
        [IO.File]::WriteAllText("$work/PlayerActivity.java",$probe)
        $sources = @($sources | Where-Object { $_ -ne $activity }) +
            @("$work/PlayerActivity.java","$PSScriptRoot/android/tests/FrameActivity.java")
    }
    Invoke-Tool $javac (@('-source','8','-target','8','-encoding','UTF-8','-bootclasspath',"$androidJar;$bt/core-lambda-stubs.jar",
        '-d',"$work/classes","$work/PlayerConfig.java") + $sources)
    $classes = @(Get-ChildItem -LiteralPath "$work/classes" -Recurse -Filter '*.class' |
        Where-Object {
            ($postEnabled -or $_.BaseName -notmatch '^PostPass(?:\$|$)') -and
            ($particles -or $_.BaseName -notmatch '^ParticleBatch(?:\$|$)') -and
            (($particles -and $DevelopmentFeed) -or $_.BaseName -notmatch '^ParticleProbe(?:\$|$)')
        } | ForEach-Object FullName)
    Invoke-Tool $java (@('-cp',"$bt/lib/d8.jar",'com.android.tools.r8.D8','--release','--min-api','26',
        '--lib',$androidJar,'--output',$work) + $classes)
    $archive = [IO.Compression.ZipFile]::Open("$work/raw.apk", 'Update')
    try {
        $info = [ordered]@{applicationId=$Package; title=$Label; build=$VersionCode; version=$VersionName}
        $record = $archive.CreateEntry('assets/player.identity.json', 'NoCompression').Open()
        try { $record.Write([Text.Encoding]::UTF8.GetBytes(($info | ConvertTo-Json -Compress))) }
        finally { $record.Dispose() }
        if ($ModuleDirectory) {
            if (!$Game -or $ComparisonEntry) { throw 'Module inventory requires one project player' }
            $set=Read-BePlayerModules $ModuleDirectory 'android' $Package $VersionName $VersionCode
            $expectedModules=$set.Manifest
            foreach ($moduleLeaf in $set.Files.Keys) {
                $path="assets/modules/$moduleLeaf"
                if ($archive.GetEntry($path)) { throw "Duplicate player module file: $path" }
                $content=$archive.CreateEntry($path,'NoCompression').Open()
                try { $content.Write($set.Files[$moduleLeaf]) } finally { $content.Dispose() }
            }
        }
        if ($archive.GetEntry('assets/base.bemesh') -or $archive.GetEntry('assets/main.bemesh')) { throw 'Unexpected staged scene' }
        # Bundletool imports exactly these same APK assets into the base module.
        if ($archive.GetEntry('assets/post.vert') -or $archive.GetEntry('assets/post.frag')) { throw 'Unexpected staged post shaders' }
        if ($postEnabled) {
            $shaders=& "$PSScriptRoot/windows/post-shader.ps1" -Volume $postVolume -Backend gles
            foreach ($stage in 'Vertex','Fragment') {
                $extension=$stage -eq 'Vertex' ? 'vert' : 'frag'
                $stream=$archive.CreateEntry("assets/post.$extension",'NoCompression').Open()
                try { $stream.Write([Text.Encoding]::UTF8.GetBytes($shaders[$stage])) }
                finally { $stream.Dispose() }
            }
        }
        if ($null -ne $mainData) {
            $main = $archive.CreateEntry('assets/main.bemesh', 'NoCompression').Open()
            try { $main.Write($mainData) } finally { $main.Dispose() }
        }
        if ($sceneLength) {
            $mesh = $archive.CreateEntry('assets/base.bemesh', 'NoCompression').Open()
            try { $mesh.Write($sceneData) } finally { $mesh.Dispose() }
        }
        foreach ($density in $icons.Keys) {
            $item = $archive.GetEntry("res/mipmap-$density-v4/ic_launcher.png")
            if (!$item) { throw "Missing launcher icon: $density" }
            $stream = $item.Open()
            try { $hash = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($stream)) }
            finally { $stream.Dispose() }
            if ($hash -ne (Get-FileHash -LiteralPath "$IconDir/icon-$($icons[$density]).png").Hash) { throw "APK icon mismatch: $density" }
        }
        $entries = @('classes.dex') + @($abis.Keys | ForEach-Object { "lib/$_/libblackengine.so" })
        if ($variantEntry) { $entries += @($abis.Keys | ForEach-Object { "lib/$_/libbevariant.so" }) }
        if ($BaseTexture) {
            $base = $archive.CreateEntry('assets/base.betex', 'NoCompression').Open()
            try { $base.Write($pixels) } finally { $base.Dispose() }
        }
        if ($BaseAudio) {
            $audio = $archive.CreateEntry('assets/base.beaudio', 'NoCompression').Open()
            try { $audio.Write($bank) } finally { $audio.Dispose() }
        }
        foreach ($entry in $entries) {
            [IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive, "$work/$entry", $entry, 'NoCompression') | Out-Null
        }
    } finally { $archive.Dispose() }
    if ($AppBundle) {
        if (!$Keystore) { New-DevelopmentSignature $work }
        New-PlayerBundle -Work $work -BuildTools $bt -PlatformJar $androidJar -Jdk $Jdk -Tool $Bundletool `
            -Keystore $Keystore -KeyAlias $KeyAlias -Package $Package -VersionCode $VersionCode -VersionName $VersionName
        $output = [IO.Directory]::CreateDirectory([IO.Path]::GetFullPath($OutDir)).FullName
        $final = Join-Path $output "$Name.aab"
        $partial = Join-Path $output ('.aab-' + [guid]::NewGuid().ToString('N'))
        try {
            if ($ModuleDirectory) { Assert-BePublishedModules "$work/signed.aab" $expectedModules }
            [IO.File]::Copy("$work/signed.aab",$partial)
            Confirm-AndroidPost
            [IO.File]::Move($partial,$final,$true)
        } finally { [IO.File]::Delete($partial) }
        "AAB=$final"
        "PACKAGE=$Package"
        "SHA256=$((Get-FileHash -LiteralPath $final).Hash)"
        return
    }
    Invoke-Tool "$bt/zipalign.exe" @('-P','16','4',"$work/raw.apk","$work/aligned.apk")
    $signer = @('-jar',"$bt/lib/apksigner.jar")
    if ($Keystore) {
        $auth = @('--ks',$Keystore,'--ks-key-alias',$KeyAlias)
    } else {
        New-DevelopmentSignature $work
        $auth = @('--key',"$work/dev.pk8",'--cert',"$work/dev.cer")
    }
    Invoke-Tool $java ($signer + 'sign' + $auth + @('--out',"$work/signed.apk","$work/aligned.apk"))
    Invoke-Tool $java ($signer + @('verify','--verbose',"$work/signed.apk"))
    Invoke-Tool "$bt/zipalign.exe" @('-c','-P','16','4',"$work/signed.apk")
    if ($ModuleDirectory) { Assert-BePublishedModules "$work/signed.apk" $expectedModules }
    $final = Join-Path $OutDir "$Name.apk"
    if ($comparison) {
        $null=& "$PSScriptRoot/android/preview/output.ps1" -OutDir $OutDir
        $report=[ordered]@{format='be.android-comparison/1';package=$Package;project=$ComparisonSources.applicationId
            template=$ComparisonSources.template;schema=$primary.Schema;sourceA=$primary.Digest;sourceB=$alternate.Digest
            sha256=(Get-FileHash -LiteralPath "$work/signed.apk").Hash}
        # Publish both files with one same-volume rename. Never replace an
        # existing directory, including one created during the build.
        $pending=Join-Path (Split-Path $OutDir -Parent) ('.pending-'+[guid]::NewGuid().ToString('N'))
        [void][IO.Directory]::CreateDirectory($pending)
        try {
            [IO.File]::Copy("$work/signed.apk","$pending/$Name.apk",$false)
            [IO.File]::WriteAllText("$pending/comparison.json",($report | ConvertTo-Json))
            Confirm-AndroidPost
            [IO.Directory]::Move($pending,$OutDir)
        } catch {
            [IO.File]::Delete("$pending/$Name.apk")
            [IO.File]::Delete("$pending/comparison.json")
            [IO.Directory]::Delete($pending,$false)
            throw
        }
        "Offline A/B preview: A=$($primary.Digest) B=$($alternate.Digest)"
    } else {
        [void][IO.Directory]::CreateDirectory($OutDir)
        $partial = Join-Path $OutDir ('.apk-' + [guid]::NewGuid().ToString('N'))
        try {
            [IO.File]::Copy("$work/signed.apk",$partial)
            Confirm-AndroidPost
            [IO.File]::Move($partial,$final,$true)
        } finally { [IO.File]::Delete($partial) }
    }
    "APK=$final"
    "PACKAGE=$Package"
    "SHA256=$((Get-FileHash -LiteralPath $final).Hash)"
} finally {
    Close-BeRunCache $run
}
