param(
    [Parameter(Mandatory)][string]$Package,
    [string]$Out,
    [string]$EmbedLib = '',
    [string]$Identity = ''
)
$ErrorActionPreference = 'Stop'
$Package = (Resolve-Path -LiteralPath $Package).Path
if (!$Out) { $Out = Join-Path (Split-Path -Parent $Package) 'ios-device' }
if (!$env:DEVELOPER_DIR) {
    if (Test-Path -LiteralPath '/Applications/Xcode.app/Contents/Developer') {
        $env:DEVELOPER_DIR = '/Applications/Xcode.app/Contents/Developer'
    } else { throw 'Set DEVELOPER_DIR to an Xcode installation.' }
}
$Out = [IO.Path]::GetFullPath($Out)
$work = Join-Path $Out 'work'
$payload = Join-Path $Out 'Payload'
$app = Join-Path $payload 'BlackEngine.app'
$ipa = Join-Path $Out 'BlackEngine-unsigned.ipa'
foreach ($p in $work, $payload) {
    if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Recurse -Force }
}
if (Test-Path -LiteralPath $ipa) { Remove-Item -LiteralPath $ipa -Force }
$null = [IO.Directory]::CreateDirectory($Out)
Expand-Archive -LiteralPath $Package -DestinationPath $work -Force
$embedLockTool=Join-Path $PSScriptRoot 'embed-lock.ps1'
if(!(Test-Path -LiteralPath $embedLockTool -PathType Leaf)){throw 'BlackEngine Apple Embed verifier is missing'}
. $embedLockTool
$embed=Read-BeIosEmbedLock $work
$pinnedEmbed=$embed.Device
if($EmbedLib){
    $requestedEmbed=(Get-Item -LiteralPath $EmbedLib -Force).FullName
    $expectedHash=$embed.Receipt.libraries.device.sha256
    if((Get-FileHash -LiteralPath $requestedEmbed -Algorithm SHA256).Hash.ToLowerInvariant() -cne $expectedHash){
        throw 'Explicit iOS Embed library does not match the pinned arm64 device archive.'
    }
    $pinnedEmbed=$requestedEmbed
}
$EmbedLib=$pinnedEmbed
$player = Join-Path $work 'Player'
$null = [IO.Directory]::CreateDirectory($app)

$scene = Get-Content -LiteralPath (Join-Path $player 'SceneBuild.swift') -Raw
$appId = if ($scene -match 'applicationID = "([^"]+)"') { $Matches[1] } else { 'com.neko233.blackengine.player' }
$sdk = (& xcrun --sdk iphoneos --show-sdk-path).Trim()
if ($LASTEXITCODE -ne 0 -or !$sdk) { throw 'xcrun iphoneos SDK not found' }

$sources = @(Get-ChildItem -LiteralPath $player -Filter '*.swift' | Sort-Object Name | ForEach-Object FullName)
$args = @(
    '--sdk','iphoneos','swiftc','-target','arm64-apple-ios16.0','-sdk',$sdk,
    '-O','-whole-module-optimization','-module-name','BlackEngine',
    '-import-objc-header',(Join-Path $player 'Bridge.h')
) + $sources + @(
    $EmbedLib,
    '-framework','UIKit','-framework','Metal','-framework','MetalKit','-framework','QuartzCore','-framework','CoreText','-framework','CoreGraphics',
    '-framework','GameController','-framework','AVFoundation','-framework','Foundation',
    '-framework','CryptoKit','-framework','Security','-lresolv',
    '-o',(Join-Path $app 'BlackEngine')
)
& xcrun @args
if ($LASTEXITCODE -ne 0) { throw 'Swift device compilation failed' }
$arch=& xcrun lipo -archs (Join-Path $app 'BlackEngine')
if($LASTEXITCODE -ne 0 -or $arch.Trim() -cne 'arm64'){throw "Expected an arm64-only iOS device binary, got: $arch"}

foreach ($name in 'default.bemesh','default.betex','default.beaudio','gameplay.wanglib','gameplay.pack.json','modules.json','Player.metal','game.json') {
    $src = Join-Path $player $name
    if (Test-Path -LiteralPath $src -PathType Leaf) { Copy-Item -LiteralPath $src -Destination $app -Force }
}
$hd = Join-Path $player 'hd'
if (Test-Path -LiteralPath (Join-Path $hd 'manifest.json') -PathType Leaf) {
    Copy-Item -LiteralPath $hd -Destination (Join-Path $app 'hd') -Recurse -Force
}

$plist = @"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleExecutable</key><string>BlackEngine</string>
  <key>CFBundleIdentifier</key><string>$appId</string>
  <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
  <key>CFBundleName</key><string>BlackEngine</string>
  <key>CFBundleDisplayName</key><string>BlackEngine Demo iOS</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>CFBundleSupportedPlatforms</key><array><string>iPhoneOS</string></array>
  <key>DTPlatformName</key><string>iphoneos</string>
  <key>LSRequiresIPhoneOS</key><true/>
  <key>MinimumOSVersion</key><string>16.0</string>
  <key>UIDeviceFamily</key><array><integer>1</integer></array>
  <key>UIApplicationSceneManifest</key><dict><key>UIApplicationSupportsMultipleScenes</key><false/></dict>
  <key>UILaunchScreen</key><dict/>
  <key>UIRequiresFullScreen</key><true/>
  <key>UISupportedInterfaceOrientations</key><array><string>UIInterfaceOrientationPortrait</string></array>
  <key>GCSupportsControllerUserInteraction</key><true/>
  <key>GCSupportedGameControllers</key><array><dict><key>ProfileName</key><string>ExtendedGamepad</string></dict></array>
</dict>
</plist>
"@
Set-Content -LiteralPath (Join-Path $app 'Info.plist') -Value $plist -Encoding utf8NoBOM
Set-Content -LiteralPath (Join-Path $app 'PkgInfo') -Value 'APPL????' -Encoding ascii -NoNewline
if ($Identity) {
    & codesign --force --sign $Identity --timestamp=none $app
    if ($LASTEXITCODE -ne 0) { throw 'Device codesign failed' }
}
& ditto -c -k --keepParent --norsrc $payload $ipa
if ($LASTEXITCODE -ne 0) { throw 'IPA packaging failed' }
"ipa=$ipa"
"ipa-unsigned=$([string]::IsNullOrEmpty($Identity))"
