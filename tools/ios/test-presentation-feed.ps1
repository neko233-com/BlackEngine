#requires -Version 7.7
param([string]$DeveloperDirectory = '/Applications/Xcode.app/Contents/Developer')
$ErrorActionPreference = 'Stop'
if (!$IsMacOS -or [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'Arm64') {
    throw 'Presentation feed verification requires arm64 macOS and Xcode'
}
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
. "$root/scripts/guard.ps1"
$run = New-BeRunCache
$errors = Join-Path $run.FullName 'ios-typecheck-errors.txt'
$previousDeveloperDirectory = $env:DEVELOPER_DIR
try {
    $env:DEVELOPER_DIR = (Get-Item -LiteralPath $DeveloperDirectory).FullName
    $xcrun = (Get-Command 'xcrun' -CommandType Application).Source
    $source = "$PSScriptRoot/PresentationFeed.swift"
    $signature = "$PSScriptRoot/UpdateSignature.swift"
    $probe = "$PSScriptRoot/tests/presentation/FeedProbe.swift"
    $scope = Join-Path $run.FullName 'SceneBuild.swift'
    [IO.File]::WriteAllText($scope,'enum SceneBuild { static let applicationID = "com.blackengine.presentationfirst" }')
    $sdk = (Invoke-BeProcess $xcrun @('--sdk','iphoneos','--show-sdk-path') 30 -SlotWaitSeconds 30).Trim()
    $null = Invoke-BeProcess $xcrun @('--sdk','iphoneos','swiftc','-sdk',$sdk,'-target','arm64-apple-ios15.0',
                                     '-swift-version','6','-typecheck',$scope,$signature,$source) 70 -SlotWaitSeconds 30 -ErrorFile $errors
    $exe = Join-Path $run.FullName 'FeedProbe'
    $errors = Join-Path $run.FullName 'macos-build-errors.txt'
    $null = Invoke-BeProcess $xcrun @('--sdk','macosx','swiftc','-swift-version','6','-parse-as-library',
                                     $source,$signature,$probe,'-o',$exe) 90 -SlotWaitSeconds 30 -ErrorFile $errors
    $validated = Invoke-BeBuildBin -Wang (Get-Wang) -Root $root -Entry "$root/src/tools/ValidatePresentation.wang" `
        -OutDir (Join-Path $run.FullName 'validator') -TimeoutSeconds 150 -SlotWaitSeconds 30 -RequireOwnership `
        -ExtraArgs @('--backend','native','--no-plugins')
    $lesson = "$root/examples/cinematic-lessons/signal-pursuit"
    Invoke-BeProcess $exe @($validated.Exe.FullName,$run.FullName,"$lesson/main.cinematic.json","$lesson/main.director.json") 90 -SlotWaitSeconds 30
} catch {
    if ($errors -and (Test-Path -LiteralPath $errors)) {
        $diagnostics = Get-Content -LiteralPath $errors -Tail 20
        if ($diagnostics) { throw "$($_.Exception.Message)`n$($diagnostics -join [char]10)" }
    }
    throw
} finally {
    $env:DEVELOPER_DIR = $previousDeveloperDirectory
    Close-BeRunCache $run
}
