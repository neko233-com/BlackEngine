param(
    [Parameter(Mandatory)][string]$Package,
    [string]$Out,
    [switch]$Launch,
    [string]$Udid = ''
)
$ErrorActionPreference = 'Stop'
$Package = (Resolve-Path -LiteralPath $Package).Path
if (!$Out) { $Out = Join-Path (Split-Path -Parent $Package) 'ios-simulator' }
if (!(Test-Path -LiteralPath '/Applications/Xcode.app/Contents/Developer') -and !$env:DEVELOPER_DIR) {
    throw 'Set DEVELOPER_DIR to an Xcode installation.'
}
if (!$env:DEVELOPER_DIR) { $env:DEVELOPER_DIR = '/Applications/Xcode.app/Contents/Developer' }
$Out = [IO.Path]::GetFullPath($Out)
$work = Join-Path $Out 'work'
$app = Join-Path $Out 'BlackEngine.app'
if (Test-Path -LiteralPath $work) { Remove-Item -LiteralPath $work -Recurse -Force }
if (Test-Path -LiteralPath $app) { Remove-Item -LiteralPath $app -Recurse -Force }
$null = [IO.Directory]::CreateDirectory($Out)
Expand-Archive -LiteralPath $Package -DestinationPath $work -Force
$embedLockTool=Join-Path $PSScriptRoot 'embed-lock.ps1'
if(!(Test-Path -LiteralPath $embedLockTool -PathType Leaf)){throw 'BlackEngine Apple Embed verifier is missing'}
. $embedLockTool
$embed=Read-BeIosEmbedLock $work
$player = Join-Path $work 'Player'
$null = [IO.Directory]::CreateDirectory($app)

$scene = Get-Content -LiteralPath (Join-Path $player 'SceneBuild.swift') -Raw
$appId = if ($scene -match 'applicationID = "([^"]+)"') { $Matches[1] } else { 'com.neko233.blackengine.player' }
$sdk = (& xcrun --sdk iphonesimulator --show-sdk-path).Trim()
if ($LASTEXITCODE -ne 0 -or !$sdk) { throw 'xcrun iphonesimulator SDK not found' }

$sources = @(Get-ChildItem -LiteralPath $player -Filter '*.swift' | Sort-Object Name | ForEach-Object FullName)
$projectSpec = Get-Content -LiteralPath (Join-Path $work 'project.yml') -Raw
$conditions = @()
if ($projectSpec -cmatch '(?m)^\s*SWIFT_ACTIVE_COMPILATION_CONDITIONS: "\$\(inherited\) ([A-Z_ ]+)"\s*$') {
    foreach ($flag in $Matches[1].Split(' ',[StringSplitOptions]::RemoveEmptyEntries)) {
        if ($flag -cnotin 'BE_POST','BE_PRESENTATION','BE_PARTICLES') { throw 'Unknown Player compilation condition' }
        $conditions += @('-D',$flag)
    }
}
$args = @(
    '--sdk','iphonesimulator','swiftc','-target','arm64-apple-ios16.0-simulator','-sdk',$sdk,
    '-O','-whole-module-optimization','-module-name','BlackEngine',
    '-import-objc-header',(Join-Path $player 'Bridge.h')
) + $conditions + $sources + @(
    '-L',(Split-Path -Parent $embed.Simulator),'-lwang_embed',
    '-framework','UIKit','-framework','Metal','-framework','MetalKit','-framework','QuartzCore','-framework','CoreText','-framework','CoreGraphics',
    '-framework','GameController','-framework','AVFoundation','-framework','Foundation',
    '-framework','CryptoKit','-framework','Security','-lresolv',
    '-o',(Join-Path $app 'BlackEngine')
)
if([IO.File]::Exists("$player/Live2DDraw.c")){
    & xcrun --sdk iphonesimulator clang -target arm64-apple-ios16.0-simulator -isysroot $sdk -std=gnu11 -Wno-deprecated-declarations -O2 -c "$player/Live2DDraw.c" -o "$work/live2d.o"
    if($LASTEXITCODE){throw 'Live2D simulator compilation failed'}
    $args+=@("$work/live2d.o",'-framework','GLKit','-framework','OpenGLES')
}
& xcrun @args
if ($LASTEXITCODE -ne 0) { throw 'Swift simulator compilation failed' }
$arch=& xcrun lipo -archs (Join-Path $app 'BlackEngine')
if($LASTEXITCODE -ne 0 -or $arch.Trim() -cne 'arm64'){throw "Expected an arm64-only iOS Simulator binary, got: $arch"}

foreach ($name in 'default.bemesh','default.betex','default.beaudio','gameplay.wanglib','gameplay.pack.json','modules.json',
                   'Player.metal','Post.metal','game.json','updates.json','presentation.wanglib','presentation.json',
                   'live2d.belive','live2d.json','PurismCore-LICENSE.txt') {
    $src = Join-Path $player $name
    if (Test-Path -LiteralPath $src -PathType Leaf) { Copy-Item -LiteralPath $src -Destination $app -Force }
}
$catalog = Join-Path $player 'Assets.xcassets'
$appIcon = Join-Path $catalog 'AppIcon.appiconset'
$appIconManifest = Join-Path $appIcon 'Contents.json'
if (!(Test-Path -LiteralPath $appIconManifest -PathType Leaf)) {
    throw 'iOS export is missing its AppIcon asset catalog.'
}
$assetInfo = Join-Path $work 'asset-info.plist'
& xcrun --sdk iphonesimulator actool --compile $app --platform iphonesimulator `
    --minimum-deployment-target 16.0 --target-device iphone --target-device ipad `
    --app-icon AppIcon --output-partial-info-plist $assetInfo $catalog
if ($LASTEXITCODE -ne 0 -or !(Test-Path -LiteralPath (Join-Path $app 'Assets.car') -PathType Leaf)) {
    throw 'iOS app icon asset compilation failed.'
}
$assetInfoTool = Join-Path $PSScriptRoot 'MergeAssetInfo.swift'
$hd = Join-Path $player 'hd'
if (Test-Path -LiteralPath (Join-Path $hd 'manifest.json') -PathType Leaf) {
    Copy-Item -LiteralPath $hd -Destination (Join-Path $app 'hd') -Recurse -Force
}

$orientations = if ($projectSpec.Contains('UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight')) {
    '<string>UIInterfaceOrientationLandscapeLeft</string><string>UIInterfaceOrientationLandscapeRight</string>'
} else { '<string>UIInterfaceOrientationPortrait</string>' }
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
  <key>CFBundleSupportedPlatforms</key><array><string>iPhoneSimulator</string></array>
  <key>DTPlatformName</key><string>iphonesimulator</string>
  <key>LSRequiresIPhoneOS</key><true/>
  <key>MinimumOSVersion</key><string>16.0</string>
  <key>UIDeviceFamily</key><array><integer>1</integer><integer>2</integer></array>
  <key>CADisableMinimumFrameDurationOnPhone</key><true/>
  <key>UIApplicationSceneManifest</key><dict><key>UIApplicationSupportsMultipleScenes</key><false/></dict>
  <key>UILaunchScreen</key><dict/>
  <key>UIRequiresFullScreen</key><true/>
  <key>UISupportedInterfaceOrientations</key><array>$orientations</array>
  <key>GCSupportsControllerUserInteraction</key><true/>
  <key>GCSupportedGameControllers</key><array><dict><key>ProfileName</key><string>ExtendedGamepad</string></dict></array>
</dict>
</plist>
"@
Set-Content -LiteralPath (Join-Path $app 'Info.plist') -Value $plist -Encoding utf8NoBOM
& swift $assetInfoTool (Join-Path $app 'Info.plist') $assetInfo
if ($LASTEXITCODE -ne 0) { throw 'Could not apply the iOS app icon metadata.' }
Set-Content -LiteralPath (Join-Path $app 'PkgInfo') -Value 'APPL????' -Encoding ascii -NoNewline
& codesign --force --sign - --timestamp=none $app
if ($LASTEXITCODE -ne 0) { throw 'codesign failed' }
"simulator-app=$app"

if ($Launch) {
    if (!$Udid) {
        $booted = (& xcrun simctl list devices booted) -match '\(([0-9A-F-]{36})\)'
        if ($booted -and $booted -match '\(([0-9A-F-]{36})\)') { $Udid = $Matches[1] }
    }
    if (!$Udid) { throw 'No booted simulator; pass -Udid' }
    & xcrun simctl boot $Udid 2>$null
    & xcrun simctl bootstatus $Udid -b | Out-Null
    & xcrun simctl terminate $Udid $appId 2>$null
    & xcrun simctl install $Udid $app
    if ($LASTEXITCODE -ne 0) { throw 'simctl install failed' }
    & xcrun simctl launch $Udid $appId
    if ($LASTEXITCODE -ne 0) { throw 'simctl launch failed' }
}
