#requires -Version 7.7
param([switch]$InteropOnly, [string]$EmbedLibrary, [string]$DeveloperDirectory='/Applications/Xcode.app/Contents/Developer')
$ErrorActionPreference='Stop'
if (!$IsMacOS -or [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'Arm64') {
    throw 'Requires arm64 macOS and Xcode'
}
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
. "$root/scripts/guard.ps1"
$run = New-BeRunCache
$prev = $env:DEVELOPER_DIR
$errors = Join-Path $run.FullName 'typecheck.log'
try {
    $env:DEVELOPER_DIR = (Get-Item -LiteralPath $DeveloperDirectory).FullName
    $xcrun = (Get-Command xcrun -CommandType Application).Source
    $bridge = Join-Path $run.FullName 'Bridge.h'
    $export = Get-Content -LiteralPath "$root/tools/pack-ios.ps1" -Raw
    $header = [regex]::Match($export,'(?ms)^#include "WangEmbed.h".*?^\s*int64_t next,.*?;')
    if (!$header.Success) { throw 'Missing Swift export bridge declarations' }
    [IO.File]::WriteAllText($bridge,$header.Value)
    $scope = Join-Path $run.FullName 'SceneBuild.swift'
    [IO.File]::WriteAllText($scope,@'
enum SceneBuild { static let sha256 = ""; static let applicationID = "com.blackengine.presentationplayer" }
let beGamepadMap: [Int32] = [1,2,4,8,16,32,64,128]
let beSpritePipeline: Int32 = 0
let beInitialGrade = WangPresentation.Grade.disabled
'@)
    $sdk = (Invoke-BeProcess $xcrun @('--sdk','iphoneos','--show-sdk-path') 30 -SlotWaitSeconds 30).Trim()
    $sources = @('Player.swift','MetalSubmission.swift','PlayerUI.swift','PadState.swift','AppleGamepad.swift',
        'PlayerAudio.swift','Behavior.swift','Feed.swift','BundleFeed.swift','UpdateSignature.swift','Bem3.swift',
        'GameLogger.swift','DebugConsole.swift','WangGame.swift','Post.swift','PresentationFeed.swift','WangPresentation.swift') |
        ForEach-Object { Join-Path $PSScriptRoot $_ }
    $br = @('-Xcc',"-I$PSScriptRoot",'-Xcc',"-I$PSScriptRoot/..",'-import-objc-header',$bridge)
    $null = Invoke-BeProcess $xcrun (@('--sdk','iphoneos','swiftc','-sdk',$sdk,'-target','arm64-apple-ios16.0',
        '-swift-version','5','-D','BE_POST','-D','BE_PRESENTATION','-typecheck')+$br+@($scope)+@($sources)) `
        100 -SlotWaitSeconds 30 -ErrorFile $errors
    $metal = Join-Path $run.FullName 'Post.metal'
    [IO.File]::WriteAllText($metal,(& "$PSScriptRoot/presentation-post.ps1"))
    foreach ($apple in 'iphoneos','iphonesimulator') {
        $errors = Join-Path $run.FullName "post-metal-$apple.log"
        $target = if ($apple -ceq 'iphoneos') { 'air64-apple-ios16.0' } else { 'air64-apple-ios16.0-simulator' }
        $null = Invoke-BeProcess $xcrun @('--sdk',$apple,'metal','-c','-target',$target,$metal,'-o',
            (Join-Path $run.FullName "$apple.air")) 65 -SlotWaitSeconds 30 -ErrorFile $errors
    }
    if ($EmbedLibrary) {
        if (!$InteropOnly) { throw 'An explicit test library requires -InteropOnly' }
        $item = Get-Item -LiteralPath $EmbedLibrary -Force
        if ($item.PSIsContainer -or $item.LinkType) { throw 'Expected a regular macOS arm64 test library' }
        $linked = $item.FullName
        $provenance = 'explicit macOS arm64 interop library'
    } else {
        $kit = & "$root/tools/apple/build-embed.ps1" -Action Status | ConvertFrom-Json
        if (!$kit.manifestValid -or !$kit.headerValid -or !$kit.hashesValid -or $kit.abiVersion -ne 2 -or
            (!$kit.installed -and !($InteropOnly -and $kit.reason -ceq 'compiler-hash-mismatch'))) {
            throw "Apple Embed verification failed ($($kit.reason))"
        }
        $embed = @($kit.targets | Where-Object triple -ceq 'aarch64-apple-darwin')
        if ($embed.Count -ne 1) { throw 'Missing native macOS arm64 Embed archive' }
        $linked = $embed[0].library
        $provenance = $kit.reason
    }
    $archive = Join-Path $run.FullName 'presentation.wanglib'
    $module = & "$PSScriptRoot/build-presentation.ps1" -OutFile $archive | ConvertFrom-Json
    $exe = Join-Path $run.FullName 'PlayerPresentationProbe'
    $errors = Join-Path $run.FullName 'probe-build.log'
    $null = Invoke-BeProcess $xcrun (@('--sdk','macosx','swiftc','-parse-as-library','-swift-version','5')+$br+@(
        "$PSScriptRoot/PresentationFeed.swift","$PSScriptRoot/UpdateSignature.swift","$PSScriptRoot/WangPresentation.swift",
        "$PSScriptRoot/tests/presentation/PlayerProbe.swift",$linked,'-lresolv','-framework','Security',
        '-framework','SystemConfiguration','-o',$exe)) 100 -SlotWaitSeconds 30 -ErrorFile $errors
    $lesson = "$root/examples/cinematic-lessons/signal-pursuit"
    Invoke-BeProcess $exe @($archive,$run.FullName,"$lesson/main.cinematic.json","$lesson/main.director.json") 80 -SlotWaitSeconds 30
    [ordered]@{ok=$true;iphoneOS='arm64 target typechecked';embed='macOS arm64 native host';interopOnly=[bool]$InteropOnly;
        metalTargets=@('iphoneos','iphonesimulator');embedProvenance=$provenance;wbcMethods=$module.methods} | ConvertTo-Json -Compress
} catch {
    if (Test-Path -LiteralPath $errors) { throw "$($_.Exception.Message)`n$((Get-Content -LiteralPath $errors -Tail 45) -join [char]10)" }
    throw
} finally {
    $env:DEVELOPER_DIR = $prev
    Close-BeRunCache $run
}
