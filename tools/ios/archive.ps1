#requires -Version 7.4
param(
    [Parameter(Mandatory)][ValidatePattern('\A[A-Z0-9]{10}\z')][string]$Team,
    [string]$ExportOptions
)
$ErrorActionPreference = 'Stop'
if (!$IsMacOS) { throw 'Signed iOS archive requires macOS, Xcode and an Apple development team' }
foreach ($cmd in 'xcodegen','xcodebuild','codesign','xcrun','plutil') {
    Get-Command $cmd -CommandType Application -ErrorAction Stop | Out-Null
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
    & xcodegen generate --spec project.yml
    if ($LASTEXITCODE) { throw 'XcodeGen failed' }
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
    if ($LASTEXITCODE -or 'arm64' -cnotin ($arch -split '\s+')) { throw 'Missing arm64 player' }
    $imports = & xcrun otool -L "$app/$binary"
    $fallback = Test-Path -LiteralPath Player/WebFallback.swift -PathType Leaf
    if ($LASTEXITCODE -or [bool]($imports -match '/WebKit\.framework/') -ne $fallback) { throw 'WebKit link mismatch' }
    if ($fallback -ne (Test-Path -LiteralPath WebFallback -PathType Container) -or
        $fallback -ne (Test-Path -LiteralPath "$app/WebFallback" -PathType Container)) {
        throw 'Unexpected Web fallback directory'
    }
    if ($expectedScope) {
        if (!($imports -match '/GameController\.framework/')) { throw 'Missing native GameController dependency' }
        $supported = & plutil -extract GCSupportsControllerUserInteraction raw -o - "$app/Info.plist"
        if ($LASTEXITCODE -or $supported -cne 'true') { throw 'Missing controller capability' }
        $profile = & plutil -extract GCSupportedGameControllers.0.ProfileName raw -o - "$app/Info.plist"
        if ($LASTEXITCODE -or $profile -cne 'ExtendedGamepad') { throw 'Missing extended gamepad profile' }
    }
    $fallbackRoot = [IO.Path]::GetFullPath("$app/WebFallback",$PWD.Path)
    if ((Get-ChildItem -LiteralPath $app -File -Recurse) | Where-Object {
        $_.Extension -in '.html','.wasm','.js','.mjs' -and (!$fallback -or $_.DirectoryName -cne $fallbackRoot)
    }) {
        throw 'Unexpected web payload'
    }
    if ((Get-Item -LiteralPath "$app/default.metallib").Length -eq 0) { throw 'Empty Metal library' }
    $hashes = [ordered]@{}
    if ($fallback) {
        if ((Test-Path -LiteralPath Player/updates.json) -or
            (Get-Content -LiteralPath WebFallback/updates.json -Raw).Trim() -cne 'null') {
            throw 'Signed updates require Metal'
        }
        $source = @(Get-ChildItem -LiteralPath WebFallback -File)
        $files = @(Get-ChildItem -LiteralPath "$app/WebFallback" -Force)
        if ($source.Count -ne $files.Count) { throw 'Unexpected Web fallback file count' }
        foreach ($file in $source) {
            $name = 'WebFallback/' + $file.Name
            $hashes[$name] = (Get-FileHash -LiteralPath "$app/$name").Hash
            if ($hashes[$name] -cne (Get-FileHash -LiteralPath $file.FullName).Hash) {
                throw "Web fallback resource mismatch: $name"
            }
        }
    }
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
        sha256=$hashes; deviceLaunchVerified=$false } | ConvertTo-Json -Depth 4 | Set-Content 'archive-report.json'
    if ($ExportOptions) {
        & xcodebuild -exportArchive -archivePath BlackEngine.xcarchive -exportPath Payload -exportOptionsPlist $ExportOptions
        if ($LASTEXITCODE) { throw 'iOS export failed' }
    }
} finally { Pop-Location }
