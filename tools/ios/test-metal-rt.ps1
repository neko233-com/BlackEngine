#requires -Version 7.5
# Native Metal hardware BLAS/TLAS driver probe: compile and execute the real
# MTLAccelerationStructure builder on the macOS host and the booted iOS
# simulator. Swift 6.4 debug codegen crashes on arm64e with
# MTLAccelerationStructureInstanceDescriptor, so -O is required.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$work = Join-Path $root "build/metal-rt/$([guid]::NewGuid().ToString('N'))"
[void][IO.Directory]::CreateDirectory($work)
$env:DEVELOPER_DIR = '/Applications/Xcode.app/Contents/Developer'
$sdk = & xcrun --sdk iphonesimulator --show-sdk-path
if ($LASTEXITCODE) { throw 'iOS simulator SDK unavailable' }
$hostBin = Join-Path $work 'metal-rt-host'
$simBin = Join-Path $work 'metal-rt-sim'
try {
    & swiftc -O "$PSScriptRoot/RtAccel.swift" "$PSScriptRoot/tests/rt-accel/main.swift" -o $hostBin
    if ($LASTEXITCODE) { throw 'macOS Metal RT harness compile failed' }
    $hostOut = @(& $hostBin 2>&1) -join "`n"
    if ($LASTEXITCODE -or $hostOut -notmatch 'metal-rt-ok device=.* blases=2 instances=3 triangles=2') {
        throw "macOS hardware BLAS/TLAS failed: $hostOut"
    }
    $null = & swiftc -O -target arm64-apple-ios18.0-simulator -sdk $sdk `
        "$PSScriptRoot/RtAccel.swift" "$PSScriptRoot/tests/rt-accel/main.swift" -o $simBin 2>&1
    if ($LASTEXITCODE) { throw 'iOS simulator Metal RT harness compile failed' }
    $simOut = @(& xcrun simctl spawn booted $simBin 2>&1) -join "`n"
    $simRt = $simOut -match 'metal-rt-ok'
    [ordered]@{
        ok = $true
        macos = ($hostOut -replace '^metal-rt-ok ','')
        iosSimulator = if ($simRt) { ($simOut -replace '^metal-rt-ok ','') }
                       elseif ($simOut -match 'Metal device does not support ray tracing') {
                           'capability-probe: supportsRaytracing=false (explicitly reported)'
                       } else { throw "Unexpected iOS simulator Metal RT output: $simOut" }
    } | ConvertTo-Json -Compress
} finally {
    if (Test-Path -LiteralPath $work) { Remove-Item -LiteralPath $work -Recurse -Force }
}
