# BlackEngine test gate: interpreter suite + native AOT smoke. No CI.
param(
    [int]$Jobs = 4,
    [switch]$SkipNative
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$wang = Join-Path $env:USERPROFILE "Desktop\Code\neko233-Projects\wang\target\debug\wang.exe"
if (-not (Test-Path -LiteralPath $wang)) { throw "wang.exe not found at $wang" }

Push-Location $root
try {
    $failed = 0

    "== interpreter suite =="
    $out = & $wang test . -j $Jobs 2>&1
    $code = $LASTEXITCODE
    $out | ForEach-Object { "  $_" }
    if ($code -ne 0) { $failed += 1 }

    if (-not $SkipNative) {
        "== native aot suite =="
        $out = & $wang test . -j $Jobs --native 2>&1
        $code = $LASTEXITCODE
        $out | ForEach-Object { "  $_" }
        if ($code -ne 0) { $failed += 1 }
    }

    if ($failed -ne 0) { throw "$failed gate(s) failed" }
    "all gates green"
}
finally {
    Pop-Location
}
