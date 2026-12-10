# be — BlackEngine one-stop local CLI (no CI, no MSVC required for the Cranelift path).
#   be build    native AOT build of src/main.wang
#   be test     interpreter suite + native suite
#   be render   run the packed binary: demo | editor | game | bench
#   be pack     versioned zip in dist\  (+ SHA256SUMS)
#   be shots    render reference frames into build\shots
#   be status   environment + capability report
param(
    [Parameter(Position = 0)][string]$Command = "status",
    [Parameter(ValueFromRemainingArguments = $true)][string[]]$Rest
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$scripts = Join-Path $root "scripts"

function Get-Wang {
    $p = Join-Path $env:USERPROFILE "Desktop\Code\neko233-Projects\wang\target\debug\wang.exe"
    if (Test-Path -LiteralPath $p) { return $p }
    throw "wang.exe not found at $p"
}

switch ($Command.ToLower()) {
    "build" { & (Join-Path $scripts "build.ps1") }
    "test" { & (Join-Path $scripts "test.ps1") }
    "pack" { & (Join-Path $scripts "pack.ps1") }
    "shots" {
        $exe = Join-Path $root "build\be\blackengine.exe"
        if (-not (Test-Path -LiteralPath $exe)) { & (Join-Path $scripts "build.ps1") | Out-Null }
        & $exe --mode shots --out (Join-Path $root "build\shots")
    }
    "render" {
        $mode = if ($Rest.Count -ge 1) { $Rest[0] } else { "demo" }
        $exe = Join-Path $root "build\be\blackengine.exe"
        if (-not (Test-Path -LiteralPath $exe)) { & (Join-Path $scripts "build.ps1") | Out-Null }
        $extra = @("--mode", $mode) + ($Rest | Select-Object -Skip 1)
        & $exe @extra
    }
    "status" {
        $wang = Get-Wang
        "root      : $root"
        "wang      : $wang"
        "wang ver  : " + (& $wang version 2>&1 | Select-Object -First 1)
        "targets   :"
        & $wang targets 2>&1 | Select-Object -First 4 | ForEach-Object { "  $_" }
        "sources   : " + ((Get-ChildItem (Join-Path $root "src") -Recurse -Filter *.wang | Measure-Object).Count) + " .wang files"
        "last shot : "
        Get-ChildItem (Join-Path $root "build\shots") -Filter *.png -ErrorAction SilentlyContinue |
            Sort-Object LastWriteTime -Descending | Select-Object -First 5 |
            ForEach-Object { "  $($_.Name)  $([math]::Round($_.Length/1MB,2)) MB" }
    }
    default {
        "usage: be <build|test|render [mode]|pack|shots|status>"
    }
}
