#!/usr/bin/env pwsh
# BlackEngine CLI (Unity-CLI style). All commands use pwsh 7.
# Project-level extensions: .be/commands/<name>.ps1 (splatted args).
# Arguments are read from the pwsh automatic variable $args.

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

$script:ExtDir = Join-Path $root '.be/commands'

function Write-Help {
    @'
be-cli - BlackEngine command line (pwsh 7)

Usage:
  pwsh -NoProfile -File tools/be-cli.ps1 <command> [args]

Built-in commands:
  help      show this text
  status    environment / backend capability report
  check     wang check src/main.wang
  build     native/auto build of src/main.wang
  test      interpreter + native test suites
  render    run the built engine or a demo script
  shots     render reference PNGs to build/shots
  pack      build versioned zip + SHA256SUMS into dist/
  doctor    verify pwsh version, wang.exe, JDK/SDK/adb availability
  ext list  list project-level extension commands
  ext new   print how to add .be/commands/<name>.ps1

Project extensions:
  Drop a script at .be/commands/<name>.ps1. Any extra arguments are passed to it.
  Example:
    pwsh -NoProfile -File tools/be-cli.ps1 mycommand --flag value
'@ | Write-Output
}

function Get-ExtNames {
    if (-not (Test-Path -LiteralPath $script:ExtDir)) { return @() }
    return @(Get-ChildItem -LiteralPath $script:ExtDir -Filter '*.ps1' -File | ForEach-Object { $_.BaseName } | Sort-Object)
}

function Invoke-Wang([string[]]$WangArgs) {
    $wang = Join-Path $env:USERPROFILE 'Desktop/Code/neko233-Projects/wang/target/debug/wang.exe'
    if (-not (Test-Path -LiteralPath $wang)) { throw "wang.exe not found: $wang" }
    & $wang @WangArgs
    if ($LASTEXITCODE -ne 0) { throw "wang command failed: $($WangArgs -join ' ')" }
}

if ($args.Count -eq 0) { Write-Help; exit 0 }
$cmd = [string]$args[0]
$rest = if ($args.Count -gt 1) { @($args[1..($args.Count - 1)]) } else { @() }

switch ($cmd) {
    'help' { Write-Help }
    'status' {
        Write-Output 'backend status:'
        Write-Output '  soft: implemented'
        Write-Output '  vulkan: partial (local GPU verified; cross platform blocked)'
        Write-Output '  metal: blocked (no Xcode)'
        Write-Output '  webgpu: planned (wasm software path only)'
        Write-Output '  wechat: planned (mini-game adapter in separate repo)'
    }
    'check' { Invoke-Wang @('check', 'src/main.wang') }
    'build' { Invoke-Wang (@('build-bin', 'src/main.wang', '--no-plugins', '-o', 'build/be-cli') + $rest) }
    'test' {
        Invoke-Wang @('test', '.', '-j', '1')
        Invoke-Wang @('test', '.', '-j', '1', '--native')
    }
    'render' { Invoke-Wang (@('run', 'src/demo_cube.wang') + $rest) }
    'shots' { Invoke-Wang @('run', 'src/main.wang', '--', 'shots') }
    'pack' { & (Join-Path $root 'scripts/pack.ps1') }
    'doctor' {
        Write-Output "pwsh=$($PSVersionTable.PSVersion.ToString())"
        $wang = Join-Path $env:USERPROFILE 'Desktop/Code/neko233-Projects/wang/target/debug/wang.exe'
        Write-Output "wang=$(Test-Path -LiteralPath $wang)"
        $jdk = Join-Path $env:LOCALAPPDATA 'Programs/jdk-27/bin/java.exe'
        Write-Output "jdk27=$(Test-Path -LiteralPath $jdk)"
        $adb = Join-Path $env:LOCALAPPDATA 'Android/Sdk/platform-tools/adb.exe'
        Write-Output "adb=$(Test-Path -LiteralPath $adb)"
        Write-Output 'iOS=blocked (no macOS/Xcode)'
    }
    'ext' {
        $action = [string]$rest
        if ($action -eq '' -or $action -eq 'list') { Get-ExtNames | ForEach-Object { Write-Output "  $_" }; if ((Get-ExtNames).Count -eq 0) { Write-Output '  (none)' } }
        elseif ($action -eq 'new') { Write-Output 'create .be/commands/<name>.ps1 with param([string[]]$Args) ...' }
        else { throw "unknown ext action: $action" }
    }
    default {
        $ext = Join-Path $script:ExtDir "$cmd.ps1"
        if (Test-Path -LiteralPath $ext) { & $ext $rest; if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE } }
        else { Write-Output "unknown command: $cmd"; Write-Help; exit 2 }
    }
}