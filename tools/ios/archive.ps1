#requires -Version 7.4
param(
    [Parameter(Mandatory)][ValidatePattern('\A[A-Z0-9]{10}\z')][string]$Team,
    [string]$ExportOptions
)
$ErrorActionPreference = 'Stop'
if (!$IsMacOS) { throw 'Signed iOS archive requires macOS, Xcode and an Apple development team' }
foreach ($cmd in 'xcodebuild','codesign','xcrun','plutil') {
    Get-Command $cmd -CommandType Application -ErrorAction Stop | Out-Null
}
$embedLockTool=Join-Path $PSScriptRoot 'embed-lock.ps1'
if(!(Test-Path -LiteralPath $embedLockTool -PathType Leaf)){throw 'Apple Embed verifier is missing from this iOS source export'}
. $embedLockTool
$embed=Read-BeIosEmbedLock $PSScriptRoot
$projectSpec=Get-Content -LiteralPath (Join-Path $PSScriptRoot 'project.yml') -Raw
foreach($required in @('ARCHS: arm64',"IPHONEOS_DEPLOYMENT_TARGET: '16.0'",'LIBRARY_SEARCH_PATHS[sdk=iphoneos*]','LIBRARY_SEARCH_PATHS[sdk=iphonesimulator*]')){
    if(!$projectSpec.Contains($required)){throw "iOS project is missing Apple arm64 Embed setting: $required"}
}
Push-Location $PSScriptRoot
try {
    $identity = Get-Content -LiteralPath 'player-identity.json' -Raw | ConvertFrom-Json -AsHashtable -DateKind String
    $expectedScope = if ($identity.applicationId -ceq 'com.neko233.blackengine.player') { '' } else { $identity.applicationId }
    if (![IO.File]::ReadAllText("$PSScriptRoot/Player/SceneBuild.swift").Contains('static let applicationID = "' + $expectedScope + '"')) {
        throw 'Unexpected update signature domain'
    }
    $probe = Join-Path ([IO.Path]::GetTempPath()) ([IO.Path]::GetRandomFileName())
    try {
        & xcrun --sdk macosx swiftc -parse-as-library Player/SceneBuild.swift Player/UpdateSignature.swift SignatureProbe.swift -o $probe
        if ($LASTEXITCODE) { throw 'CryptoKit probe compilation failed' }
        & $probe
        if ($LASTEXITCODE) { throw 'CryptoKit signature domain probe failed' }
        & xcrun --sdk macosx swiftc -parse-as-library Player/PadState.swift GamepadProbe.swift -o $probe
        if ($LASTEXITCODE) { throw 'Swift controller probe compilation failed' }
        & $probe
        if ($LASTEXITCODE) { throw 'Swift controller input probe failed' }
    } finally { [IO.File]::Delete($probe) }
    if (![IO.File]::Exists("$PSScriptRoot/BlackEngine.xcodeproj/project.pbxproj")) {
        & xcodegen generate --spec project.yml
        if ($LASTEXITCODE) { throw 'XcodeGen failed' }
    }
    & xcodebuild -project BlackEngine.xcodeproj -scheme BlackEngine -configuration Release -destination 'generic/platform=iOS' -archivePath BlackEngine.xcarchive "DEVELOPMENT_TEAM=$Team" archive
    if ($LASTEXITCODE) { throw 'iOS archive failed' }
    $apps = @(Get-ChildItem -LiteralPath 'BlackEngine.xcarchive/Products/Applications' -Directory -Filter '*.app')
    if ($apps.Count -ne 1) { throw 'Expected exactly one archived application' }
    $app = $apps[0].FullName
    & codesign --verify --deep --strict $app
    if ($LASTEXITCODE) { throw 'Invalid iOS code signature' }
    $metadata = & codesign --display --verbose=4 $app 2>&1
    if ($LASTEXITCODE -or !($metadata -cmatch "^TeamIdentifier=$Team$")) { throw 'Unexpected Apple signing team' }
    $expected = [ordered]@{CFBundleIdentifier=$identity.applicationId;CFBundleDisplayName=$identity.title
        CFBundleShortVersionString=$identity.version;CFBundleVersion=[string]$identity.build}
    foreach ($field in $expected.Keys) {
        $actual = & plutil -extract $field raw -o - "$app/Info.plist"
        if ($LASTEXITCODE -or !$expected[$field] -or $actual -isnot [string] -or
            ![string]::Equals($actual,$expected[$field],[StringComparison]::Ordinal)) {
            throw "Archive identity mismatch: $field"
        }
    }
    $platform = & plutil -extract DTPlatformName raw -o - "$app/Info.plist"
    if ($LASTEXITCODE -or $platform -cne 'iphoneos') { throw 'Not a physical iOS archive' }
    $binary = & plutil -extract CFBundleExecutable raw -o - "$app/Info.plist"
    if ($LASTEXITCODE -or $binary -cne 'BlackEngine') { throw 'Unexpected player executable' }
    $arch = & xcrun lipo -archs "$app/$binary"
    if ($LASTEXITCODE -or $arch.Trim() -cne 'arm64') { throw "Expected arm64-only player, got: $arch" }
    $imports = & xcrun otool -L "$app/$binary"
    if ($LASTEXITCODE -or $imports -match '/WebKit\.framework/') { throw 'Unexpected WebKit dependency' }
    if ($expectedScope) {
        if (!($imports -match '/GameController\.framework/')) { throw 'Missing native GameController dependency' }
        $supported = & plutil -extract GCSupportsControllerUserInteraction raw -o - "$app/Info.plist"
        if ($LASTEXITCODE -or $supported -cne 'true') { throw 'Missing controller capability' }
        $profile = & plutil -extract GCSupportedGameControllers.0.ProfileName raw -o - "$app/Info.plist"
        if ($LASTEXITCODE -or $profile -cne 'ExtendedGamepad') { throw 'Missing extended gamepad profile' }
    }
    if ((Get-ChildItem -LiteralPath $app -File -Recurse) | Where-Object {
        $_.Extension -in '.html','.wasm','.js','.mjs'
    }) {
        throw 'Unexpected web payload'
    }
    if ((Get-Item -LiteralPath "$app/default.metallib").Length -eq 0) { throw 'Empty Metal library' }
    $hashes = [ordered]@{}
    foreach ($name in $binary, 'default.metallib','default.bemesh','main.bemesh','default.betex','default.beaudio','updates.json') {
        $src = "Player/$name"
        if ($name -in 'default.bemesh','main.bemesh','default.betex','default.beaudio','updates.json' -and !(Test-Path -LiteralPath $src)) {
            if (Test-Path -LiteralPath "$app/$name") { throw "Stale resource: $name" }
            continue
        }
        $hashes[$name] = (Get-FileHash -LiteralPath "$app/$name").Hash
        if ((Test-Path -LiteralPath $src) -and $hashes[$name] -cne (Get-FileHash -LiteralPath $src).Hash) {
            throw "Resource mismatch: $name"
        }
    }
    [ordered]@{ bundleId=$identity.applicationId; title=$identity.title; version=$identity.version; build=$identity.build
        platform=$platform; arch=$arch; signatureVerified=$true
        embed=[ordered]@{abiVersion=$embed.Receipt.abiVersion;wangVersion=$embed.Receipt.wangVersion
            wangTag=$embed.Receipt.wangTag;tagCommit=$embed.Receipt.tagCommit
            compilerSha256=$embed.Receipt.compilerSha256;deviceLibrarySha256=$embed.Receipt.libraries.device.sha256}
        sha256=$hashes; deviceLaunchVerified=$false } | ConvertTo-Json -Depth 4 | Set-Content 'archive-report.json'
    if ($ExportOptions) {
        & xcodebuild -exportArchive -archivePath BlackEngine.xcarchive -exportPath Payload -exportOptionsPlist $ExportOptions
        if ($LASTEXITCODE) { throw 'iOS export failed' }
    }
} finally { Pop-Location }
