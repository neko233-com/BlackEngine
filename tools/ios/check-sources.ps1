#requires -Version 7.5
# Run inside a fresh extraction of a trusted Player source export.
param([switch]$Particles,[switch]$Post)
$ErrorActionPreference='Stop'
if (!$IsMacOS) { throw 'Requires macOS + iPhoneOS SDK + Metal toolchain' }
$sdk=& xcrun --sdk iphoneos --show-sdk-path
if ($LASTEXITCODE) { throw 'Missing iPhoneOS SDK' }
$swift=@('-typecheck','-parse-as-library','-swift-version','5','-target','arm64-apple-ios16.0','-sdk',$sdk,
         '-import-objc-header','Player/Bridge.h')
if ($Particles) { $swift+='-D','BE_PARTICLES' }
if ($Post) { $swift+='-D','BE_POST' }
if (Test-Path -LiteralPath Player/WebFallback.swift) { $swift+='-D','BE_WEB_FALLBACK' }
$swift+=@(Get-ChildItem Player -File -Filter '*.swift').FullName
& xcrun --sdk iphoneos swiftc @swift
if ($LASTEXITCODE) { throw 'Swift type check failed' }
$air=foreach ($source in (Get-ChildItem Player -File -Filter '*.metal')) {
    $file=$source.BaseName+'.air'
    & xcrun --sdk iphoneos metal -c $source.FullName -o $file
    if ($LASTEXITCODE) { throw "Metal compile failed: $file" }
    $file
}
& xcrun --sdk iphoneos metallib @air -o probe.metallib
if ($LASTEXITCODE) { throw 'Metal link failed' }
