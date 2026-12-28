#requires -Version 7.5
# Android native player. The JNI adapter loads the staged Wang WBC bundle.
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
    [string]$Sdk='',
    [string]$Ndk='',
    [string]$Jdk='',
    [string]$Keystore, [string]$KeyAlias,
    [string]$UpdateUrl, [string]$PublicKey, [switch]$DevelopmentFeed, [switch]$Bundle, [string]$AssetGroup,
    [string]$PresentationUrl, [string]$PresentationPublicKey, [string]$PresentationChannel,
    [string]$PresentationLoopbackCA,
    [string]$SignedCodeUrl, [string]$SignedCodePublicKey, [string]$SignedCodeChannel, [long]$SignedCodeMinimumEpoch,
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
foreach ($path in $Entry,$ComparisonEntry,$ProbeVariantEntry,$BaseScene,$MainScene,$BaseTexture,$BaseAudio,$PublicKey,$PresentationPublicKey,$PresentationLoopbackCA,$SignedCodePublicKey) {
    Assert-BePlayerInput $path
}
$root = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot 'wang.ps1')
$comparison=$PSBoundParameters.ContainsKey('ComparisonEntry') -or $PSBoundParameters.ContainsKey('ComparisonSources')
$presentation=[bool]($PresentationUrl -or $PresentationPublicKey -or $PresentationChannel)
$signedCode=[bool]($SignedCodeUrl -or $SignedCodePublicKey -or $SignedCodeChannel -or $SignedCodeMinimumEpoch)
$presentationKey=''
if ($presentation) {
    if (!$Project -or !$Game -or !$PresentationUrl -or !$PresentationPublicKey -or
        $PresentationChannel -cnotmatch '\A[a-z][a-z0-9_-]{0,31}\z' -or
        $PresentationUrl.Length -gt 1024 -or $Package -cnotmatch '\A[a-z][a-z0-9]{0,31}(\.[a-z][a-z0-9]{0,31}){2,}\z' -or
        $DevelopmentFeed -or $PostProbe -or $MeasureFrames -or $comparison -or $ProbeVariantEntry) {
        throw 'Presentation channel requires a formal Android project, scoped package identity and pinned publisher'
    }
    . "$PSScriptRoot/android/build-tooling/transport.ps1"
    $endpoint=Resolve-AndroidFeed $PresentationUrl
    if ($endpoint.Policy) { throw 'Android presentation feed requires HTTPS' }
    $PresentationUrl=$endpoint.Address
    $publisher=Get-Item -LiteralPath $PresentationPublicKey -Force
    if ($publisher.PSIsContainer -or $publisher.LinkType -or ($publisher.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
        $publisher.Length -ne 91) { throw 'PresentationPublicKey requires a regular canonical P-256 SPKI key' }
    $pub=[IO.File]::ReadAllBytes($publisher.FullName)
    if (![Convert]::ToHexStringLower($pub).StartsWith('3059301306072a8648ce3d020106082a8648ce3d03010703420004')) {
        throw 'PresentationPublicKey requires canonical uncompressed P-256 SPKI'
    }
    $ec=[Security.Cryptography.ECDsa]::Create()
    try {
        $n=0
        $ec.ImportSubjectPublicKeyInfo($pub,[ref]$n)
        if ($n -ne $pub.Length) { throw 'Invalid presentation publisher key' }
    } finally { $ec.Dispose() }
    $presentationKey=[Convert]::ToBase64String($pub)
}
if ($signedCode) {
    if (!$Project -or !$Game -or !$SignedCodeUrl -or !$SignedCodePublicKey -or $SignedCodeMinimumEpoch -lt 1 -or
        $SignedCodeChannel -cnotmatch '\A[a-z][a-z0-9_-]{0,31}\z' -or $SignedCodeUrl.Length -gt 1024 -or
        $Package -cnotmatch '\A[a-z][a-z0-9]{0,31}(\.[a-z][a-z0-9]{0,31}){2,}\z' -or
        $DevelopmentFeed -or $PostProbe -or $MeasureFrames -or $comparison -or $ProbeVariantEntry) {
        throw 'Signed code channel requires a formal scoped Android project, HTTPS object, Ed25519 public key and positive base epoch'
    }
    . "$PSScriptRoot/android/build-tooling/transport.ps1"
    $endpoint=Resolve-AndroidFeed $SignedCodeUrl
    if ($endpoint.Policy -or ([uri]$endpoint.Address).AbsolutePath -cnotmatch '/[a-zA-Z0-9][a-zA-Z0-9._-]{0,127}\z' -or
        $SignedCodeUrl.EndsWith('/')) { throw 'Android signed code feed requires an explicit HTTPS object filename' }
    $SignedCodeUrl=$endpoint.Address
    $publisher=Get-Item -LiteralPath $SignedCodePublicKey -Force
    if ($publisher.PSIsContainer -or $publisher.LinkType -or ($publisher.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
        $publisher.Length -ne 32) { throw 'SignedCodePublicKey requires a regular 32-byte raw Ed25519 public key' }
    $codeKey=[Convert]::ToBase64String([IO.File]::ReadAllBytes($publisher.FullName))
    $sdkPlan=& "$PSScriptRoot/android/build-embed.ps1" -Action plan -Root $root -PublisherArchives | ConvertFrom-Json
    if(!$sdkPlan.publisherSupported){throw "[blocked] Approved Android Embed $($sdkPlan.wangReleaseTag) does not expose protected signed WBC activation"}
}
if ($PresentationLoopbackCA) {
    if (!$presentation -or !$OutDir -or $UpdateUrl -or $Bundle -or $AppBundle -or $Keystore -or $KeyAlias -or $signedCode -or
        $Package -cnotmatch '\Acom\.blackengine\.presentationproof\.p[a-f0-9]{24}\z' -or
        ([uri]$PresentationUrl).Host -cne '127.0.0.1') {
        throw 'Application-scoped loopback CA is limited to an isolated HTTPS presentation probe APK'
    }
    $probePath=[IO.Path]::GetRelativePath($root,[IO.Path]::GetFullPath($OutDir)).Replace('\','/')
    if($probePath -cnotmatch '\Abuild/android-presentation-proof/[a-f0-9]{32}/apk\z'){
        throw 'Unexpected presentation probe output directory'
    }
    $fixtureCA=Get-Item -LiteralPath $PresentationLoopbackCA -Force
    if($fixtureCA.PSIsContainer -or $fixtureCA.LinkType -or ($fixtureCA.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
       $fixtureCA.Length -lt 128 -or $fixtureCA.Length -gt 8192){throw 'Expected a regular presentation proof CA certificate'}
    $certText=[IO.File]::ReadAllText($fixtureCA.FullName)
    if($certText -cnotmatch '\A-----BEGIN CERTIFICATE-----[\r\n]+[A-Za-z0-9+/=\r\n]+-----END CERTIFICATE-----[\r\n]*\z'){
        throw 'Presentation proof accepts one PEM certificate and no key material'
    }
}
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
if ($Game -and (!$Entry -or !$BaseScene)) { throw 'Game requires a staged project entry and BaseScene' }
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
    $textureDepth = 0
    try {
        & "$PSScriptRoot/update-player.ps1" -Texture -EmbeddedPlatform android -Sprites:$Sprites -ValidatePayload $pixels -LayerCount ([ref]$textureDepth)
    } catch {
        if ($Sprites) { throw 'Sprite atlas must be a single 512x512 BTX1 or BTA4 texture' }
        throw
    }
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
    if ($asset.PSIsContainer -or $asset.Extension -ne '.bemesh' -or $asset.Length -lt 216 -or $asset.Length -gt 138674680) {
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
$permission = if($presentation -or $signedCode){'<uses-permission android:name="android.permission.INTERNET"/>'}else{''}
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
if($PresentationLoopbackCA){
    $networkPolicy='<network-security-config><domain-config cleartextTrafficPermitted="false"><domain includeSubdomains="false">127.0.0.1</domain><trust-anchors><certificates src="@raw/be_presentation_proof_ca"/></trust-anchors></domain-config></network-security-config>'
    $networkAttribute='android:networkSecurityConfig="@xml/be_network"'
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

$installed=[bool](Get-BeInstalledBundle)
$androidRoot=$root
if ($installed) {
    if ($signedCode) {throw 'Protected code updates require the publisher build profile'}
    $support=& "$PSScriptRoot/platform-runtime.ps1" -Target android -Action Install
    $androidRoot=Get-BeAndroidRoot
}
$toolchainOptions=@{Action='ensure';Root=$androidRoot;RequireCached=$installed}
if($Sdk){$toolchainOptions.SdkRoot=[IO.Path]::GetFullPath($Sdk)}
$toolchain=& "$PSScriptRoot/android/ensure-toolchain.ps1" @toolchainOptions | ConvertFrom-Json -AsHashtable -DateKind String
if(!$toolchain.installed){throw 'Managed Android JDK/SDK/NDK installation did not verify'}
$Sdk=$toolchain.sdkRoot
if($Jdk -and [IO.Path]::GetFullPath($Jdk) -cne [IO.Path]::GetFullPath($toolchain.jdkHome)){
    throw 'Android packaging uses the managed Temurin JDK; system JDK overrides are not supported'
}
$Jdk=$toolchain.jdkHome
if($Ndk -and [IO.Path]::GetFullPath($Ndk) -cne [IO.Path]::GetFullPath((Join-Path $Sdk 'ndk/27.2.12479018'))){
    throw 'Android packaging uses the managed NDK 27.2.12479018'
}
$Ndk=Join-Path $Sdk 'ndk/27.2.12479018'
$ndkHost=if($IsWindows){'windows-x86_64'}elseif($IsMacOS){'darwin-x86_64'}elseif($IsLinux){'linux-x86_64'}else{throw 'Unsupported Android NDK host'}
$ndkBin=Join-Path $Ndk "toolchains/llvm/prebuilt/$ndkHost/bin"
$exeSuffix=if($IsWindows){'.exe'}else{''}
$batSuffix=if($IsWindows){'.bat'}else{''}
$clang=Join-Path $ndkBin "clang++$exeSuffix"
$java=Join-Path $Jdk "bin/java$exeSuffix"
$javac=Join-Path $Jdk "bin/javac$exeSuffix"
$jar=Join-Path $Jdk "bin/jar$exeSuffix"
$keytool=Join-Path $Jdk "bin/keytool$exeSuffix"
$bt=Join-Path $Sdk 'build-tools/35.0.0'
$platform=Join-Path $Sdk 'platforms/android-35'
$androidJar=Join-Path $platform 'android.jar'
$aapt2=Join-Path $bt "aapt2$exeSuffix"
$zipalign=Join-Path $bt "zipalign$exeSuffix"
$d8=Join-Path $bt "d8$batSuffix"
$apksigner=Join-Path $bt 'lib/apksigner.jar'
$debugKey=Join-Path $androidRoot '.env_local/android/debug.keystore'
if ($AppBundle) {
    . "$PSScriptRoot/android/build-tooling/bundle.ps1"
    $Bundletool = Resolve-Bundletool $Bundletool $toolchain.bundletoolPath
    if ($KeyAlias -match '^[-@]' -or ($Keystore -and !(Test-Path -LiteralPath $Keystore -PathType Leaf))) {
        throw 'Invalid bundle signing key or alias'
    }
}
foreach ($tool in @($clang,$java,$javac,$jar,$keytool,$androidJar,$aapt2,$zipalign,$d8,$apksigner)) {
    if (!(Test-Path -LiteralPath $tool -PathType Leaf)) { throw "Missing managed Android tool $tool" }
}
$env:JAVA_HOME=$Jdk;$env:ANDROID_HOME=$Sdk;$env:ANDROID_SDK_ROOT=$Sdk;$env:ANDROID_NDK_HOME=$Ndk

function Invoke-Tool([string]$exe, [string[]]$params) {
    & $exe @params
    if ($LASTEXITCODE) { throw "$exe failed ($LASTEXITCODE)" }
}

function New-DevelopmentSignature {
    Write-Warning 'Development signing only. For distribution supply -Keystore and -KeyAlias.'
    $store=Join-Path $androidRoot '.env_local/android'
    if(!(Test-Path -LiteralPath $store)) {[void][IO.Directory]::CreateDirectory($store)}
    $folder=Get-Item -LiteralPath $store -Force
    if($folder.LinkType -or ($folder.Attributes -band [IO.FileAttributes]::ReparsePoint)){throw 'Refusing linked Android signing directory'}
    $path=Join-Path $store 'debug.keystore'
    if(Test-Path -LiteralPath $path){
        $item=Get-Item -LiteralPath $path -Force
        if($item.PSIsContainer -or $item.LinkType -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)){throw 'Refusing linked Android debug keystore'}
    }else{
        Invoke-Tool $keytool @('-genkeypair','-keystore',$path,'-storepass','android','-keypass','android','-alias','blackengine-local',
            '-keyalg','RSA','-keysize','3072','-validity','3650','-dname','CN=BlackEngine Local Debug','-noprompt')
    }
    return $path
}

$run = New-BeRunCache
try {
    $work = [IO.Directory]::CreateDirectory((Join-Path $run.FullName 'android')).FullName
    if (!$Game -or !$Project -or !$ModuleDirectory) {
        throw 'Android packages require project gameplay and a target-tagged WBC module set'
    }
    if ($comparison -or $ProbeVariantEntry) {
        throw '[blocked] Android Embed gameplay comparison and variant probes are not wired to separate WBC sessions yet'
    }
    $set=Read-BePlayerModules $ModuleDirectory 'android' $Package $VersionName $VersionCode
    $expectedModules=$set.Manifest
    $particleSettings=& "$PSScriptRoot/read-particle-settings.ps1" -Project $Project -Sprites:$Sprites
    $particles=$null -ne $particleSettings -and [bool]$particleSettings.enabled
    if ($particles -ne ('src/BePlayerVfx.wang' -cin $expectedModules.compiled)) {
        throw 'Android particle settings differ from the staged WBC modules. Rebuild the player.'
    }
    $avatar=$false
    if($Game -and $Project -and [IO.File]::Exists("$Project/vendor/BlackEngine-Live2D/be-live2d.json")){
        . "$PSScriptRoot/live2d/mobile.ps1"
        $avatar=New-BeLive2DMobile $Project "$work/live2d"
    }
    $spirv = & "$PSScriptRoot/android/compile-vulkan.ps1" -Ndk $Ndk -Sprites:$Sprites -Particles:$particles -PostVolume $postVolume -DynamicPost:$presentation -Live2D:$avatar
    if ($presentation) {
        $presentationEntry="$PSScriptRoot/ios/PresentationRuntime.wang"
        $runtime="$work/presentation.wanglib"
        $null=Invoke-BeProcess $wang @('check',$presentationEntry,'--ownership') 90 -SlotWaitSeconds 30
        $null=Invoke-BeProcess $wang @('build-lib',$presentationEntry,'-o',$runtime,'--target','android') 150 -SlotWaitSeconds 30
        $receipt=Get-Content -LiteralPath "$work/presentation.pack.json" -Raw | ConvertFrom-Json
        if ($receipt.archive -cne 'wanglib/1' -or $receipt.target -cne 'wanglib-android' -or
            !$receipt.execution.wbc_complete -or $receipt.execution.native_slab_present -or
            $receipt.execution.hot_update_native_allowed -or $receipt.execution.skipped_functions -ne 0 -or
            $receipt.execution.unresolved_methods -ne 0) { throw 'Presentation runtime requires a complete interpreter-only Android archive' }
        $runtimeItem=Get-Item -LiteralPath $runtime -Force
        if ($runtimeItem.PSIsContainer -or $runtimeItem.LinkType -or $runtimeItem.Length -lt 8 -or $runtimeItem.Length -gt 4MB) {
            throw 'Invalid bounded Android presentation archive'
        }
        $baseGrade=if($postVolume){
            @([int]$postVolume.enabled) + @('brightness','contrast','saturation','vignette_strength','vignette_radius','bloom_threshold','bloom_strength','tonemap' |
                ForEach-Object {[int]$postVolume[$_]})
        }else{@(0,0,256,256,0,256,190,0,0)}
        $runtimeDigest=(Get-FileHash -LiteralPath $runtime -Algorithm SHA256).Hash.ToLowerInvariant()
        $client=@('be.android-presentation/1',$PresentationUrl,$PresentationChannel,$presentationKey,$runtimeDigest,$Package,($baseGrade -join ',')) -join "`n"
    }
    if ($installed) {
        $embedLibraries=@{}
        foreach ($leaf in $support.entries.Keys) { $embedLibraries[$leaf.Split('/')[0]]=Join-Path $support.root $leaf }
    } else {
        & "$PSScriptRoot/android/build-embed.ps1" -Action build -Root $root -PublisherArchives:$signedCode | ForEach-Object { Write-Host ([string]$_) }
        $embedBuild = & "$PSScriptRoot/android/build-embed.ps1" -Action status -Root $root -PublisherArchives:$signedCode | ConvertFrom-Json -AsHashtable -DateKind String
        if(!$embedBuild.verified){throw 'Android Wang Embed Release libraries failed 16 KB or compiler-hash verification'}
        $embedLibraries = @{}
        foreach ($library in @($embedBuild.libraries)) { $embedLibraries[[string]$library.abi] = [string]$library.libraryPath }
    }
    $jniSource = Join-Path $work 'android-player.cpp'
    if($signedCode){Copy-Item -LiteralPath $embedBuild.publisherHeader -Destination "$work/be-publisher-embed.h"}
    & "$PSScriptRoot/android/emit-player-embed.ps1" -OutFile $jniSource -Particles:$particles -Presentation:$presentation -ProtectedCode:$signedCode
    if($avatar){Install-BeLive2DJni $jniSource}
    $abis = [ordered]@{ 'x86_64' = 'x86_64-linux-android'; 'arm64-v8a' = 'aarch64-linux-android' }
    foreach ($abi in $abis.Keys) {
        if (!$embedLibraries.Contains($abi)) { throw "Wang Embed library missing for Android ABI $abi" }
        $folder = [IO.Directory]::CreateDirectory("$work/lib/$abi").FullName
        Copy-Item -LiteralPath $embedLibraries[$abi] -Destination "$folder/libwang_embed.so"
        $cc = @("--target=$($abis[$abi])26", '-std=c++17', '-fexceptions', '-Os', '-DNDEBUG', '-fPIC', '-shared', '-static-libstdc++',
            '-fvisibility=hidden', '-ffunction-sections', '-fdata-sections', "-I$PSScriptRoot/ios", "-L$folder",
            "-Wl,-rpath-link,$folder", '-Wl,--gc-sections,--exclude-libs,ALL,-z,defs,-z,relro,-z,now,-z,max-page-size=16384',
            '-Wl,-soname,libblackengine.so', '-s', $jniSource, "$PSScriptRoot/android/Vulkan.cpp",
            '-lwang_embed', '-lvulkan', '-landroid', '-llog', '-o', "$folder/libblackengine.so")
        if($avatar){
            Invoke-Tool $clang @("--target=$($abis[$abi])26",'-x','c','-std=gnu11','-Os','-fPIC','-fvisibility=hidden','-c',"$work/live2d/Live2DDraw.c",'-o',"$work/live2d/$abi.o")
            $cc+=@('-DBE_LIVE2D',"-I$work/live2d","-I$PSScriptRoot/live2d","$work/live2d/$abi.o",'-lm')
        }
        Invoke-Tool $clang $cc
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
    if($PresentationLoopbackCA){
        [void][IO.Directory]::CreateDirectory("$work/res/raw")
        [IO.File]::WriteAllText("$work/res/raw/be_presentation_proof_ca.pem",$certText)
    }
    Invoke-Tool $aapt2 @('compile','--no-crunch','--dir',"$work/res",'-o',"$work/icons.zip")
    $manifest = @"
<manifest xmlns:android="http://schemas.android.com/apk/res/android" package="$Package"
    android:versionCode="$VersionCode" android:versionName="$VersionName">
    <uses-sdk android:minSdkVersion="26" android:targetSdkVersion="35"/>
    <uses-feature android:name="android.hardware.vulkan.version" android:version="0x00400000" android:required="true"/>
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
    $logger=& "$PSScriptRoot/read-logger-settings.ps1" -Project $Project
    $attach=if ($logger.DebugConsole) { 'DebugConsole.attach(layout);' } else { '' }
    # The device verification harness is only available to source checkouts.
    $deviceProbe=if ($installed) {'return false;'} else {
        'if (!activity.getIntent().getBooleanExtra("beProbe",false)) return false; IdentityProbe.report(activity); return true;'
    }
    $config=$config.Replace('final class PlayerConfig {',"final class PlayerConfig { static boolean deviceProbe(android.app.Activity activity) { $deviceProbe }")
    $config=$config.Replace('final class PlayerConfig {',"final class PlayerConfig { static final int LOG_MASK=$($logger.mask); static void attachConsole(android.widget.FrameLayout layout) { $attach }")
    [IO.File]::WriteAllText("$work/PlayerConfig.java", $config)
    Invoke-Tool $aapt2 @('link','-I',$androidJar,'--manifest',"$work/AndroidManifest.xml",'-o',"$work/raw.apk","$work/icons.zip")
    $badging = & $aapt2 dump badging "$work/raw.apk"
    if ($LASTEXITCODE -or !$badging[0].StartsWith("package: name='$Package' versionCode='$VersionCode' versionName='$VersionName' ", [StringComparison]::Ordinal)) {
        throw 'AAPT2 compiled a different Android package or version'
    }
    $sources = @(Get-ChildItem -LiteralPath "$PSScriptRoot/android" -Filter '*.java' -File | ForEach-Object FullName)
    if ($installed) { $sources=@($sources | Where-Object { [IO.Path]::GetFileName($_) -ne 'IdentityProbe.java' }) }
    if ($logger.DebugConsole) { $sources+="$PSScriptRoot/android/console/DebugConsole.java" }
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
            Replace("private PlayerGame game;", "PlayerGame game;")
        [IO.File]::WriteAllText("$work/PlayerActivity.java",$probe)
        $sources = @($sources | Where-Object { $_ -ne $activity }) +
            @("$work/PlayerActivity.java","$PSScriptRoot/android/tests/FrameActivity.java")
    }
    $bootClasspath=$androidJar+[IO.Path]::PathSeparator+(Join-Path $bt 'core-lambda-stubs.jar')
    if($avatar){$sources=@(Install-BeLive2DAndroid $work $sources)}
    Invoke-Tool $javac (@('-source','8','-target','8','-encoding','UTF-8','-bootclasspath',$bootClasspath,
        '-d',"$work/classes","$work/PlayerConfig.java") + $sources)
    $classes = @(Get-ChildItem -LiteralPath "$work/classes" -Recurse -Filter '*.class' |
        Where-Object {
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
        if($avatar){
            foreach($liveLeaf in 'live2d.belive','live2d.json','PurismCore-LICENSE.txt'){
                [IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive,"$work/live2d/$liveLeaf","assets/$liveLeaf",'NoCompression')|Out-Null
            }
        }
        foreach ($moduleLeaf in $set.Files.Keys) {
            $path="assets/modules/$moduleLeaf"
            if ($archive.GetEntry($path)) { throw "Duplicate player module file: $path" }
            $content=$archive.CreateEntry($path,'NoCompression').Open()
            try { $content.Write($set.Files[$moduleLeaf]) } finally { $content.Dispose() }
        }
        if ($presentation) {
            $meta=$archive.CreateEntry('assets/presentation/client.txt','NoCompression').Open()
            try { $meta.Write([Text.Encoding]::ASCII.GetBytes($client)) } finally { $meta.Dispose() }
            [IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive,$runtime,'assets/presentation/runtime.wanglib','NoCompression') | Out-Null
        }
        if($signedCode){
            $codeClient=@('be.android-protected-code/1',$SignedCodeUrl,$Package,$SignedCodeChannel,$codeKey,
                $SignedCodeMinimumEpoch.ToString([Globalization.CultureInfo]::InvariantCulture)) -join "`n"
            $meta=$archive.CreateEntry('assets/signed-code/client.txt','NoCompression').Open()
            try{$meta.Write([Text.Encoding]::ASCII.GetBytes($codeClient))}finally{$meta.Dispose()}
        }
        if ($archive.GetEntry('assets/base.bemesh') -or $archive.GetEntry('assets/main.bemesh')) { throw 'Unexpected staged scene' }
        # Bundletool imports exactly these same APK assets into the base module.
        foreach ($shader in $spirv.Keys) {
            $path = "assets/$shader"
            if ($archive.GetEntry($path)) { throw "Duplicate Vulkan shader $path" }
            $stream = $archive.CreateEntry($path,'NoCompression').Open()
            try { $stream.Write($spirv[$shader]) } finally { $stream.Dispose() }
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
        $entries = @('classes.dex') + @($abis.Keys | ForEach-Object { "lib/$_/libblackengine.so" }) +
            @($abis.Keys | ForEach-Object { "lib/$_/libwang_embed.so" })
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
        $developmentSignature=!$Keystore
        if($developmentSignature){$Keystore=New-DevelopmentSignature;$KeyAlias='blackengine-local'}
        New-PlayerBundle -Work $work -BuildTools $bt -PlatformJar $androidJar -Jdk $Jdk -Tool $Bundletool `
            -Keystore $Keystore -KeyAlias $KeyAlias -DevelopmentSignature:$developmentSignature `
            -Package $Package -VersionCode $VersionCode -VersionName $VersionName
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
    Invoke-Tool $zipalign @('-P','16','4',"$work/raw.apk","$work/aligned.apk")
    $signer = @('-jar',$apksigner)
    if ($Keystore) {
        $auth = @('--ks',$Keystore,'--ks-key-alias',$KeyAlias)
    } else {
        $Keystore=New-DevelopmentSignature
        $auth = @('--ks',$Keystore,'--ks-key-alias','blackengine-local','--ks-pass','pass:android','--key-pass','pass:android')
    }
    Invoke-Tool $java ($signer + 'sign' + $auth + @('--out',"$work/signed.apk","$work/aligned.apk"))
    Invoke-Tool $java ($signer + @('verify','--verbose',"$work/signed.apk"))
    Invoke-Tool $zipalign @('-c','-P','16','4',"$work/signed.apk")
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
