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
  build     native AOT build of src/main.wang
  test      interpreter + native test suites
  render    run the built engine or a demo script
  shots     render reference PNGs to build/shots
  pack      build versioned zip + SHA256SUMS into dist/
  project   -Action List|Create|Info|Check|Test|Replay|Build|Play|Verify [-Project path]
  verify-project -Project path [-Installed] [-MuMu]  read back all four packages
  player    windows|android|ios|web -Project path [-VerifyInstall]
  player    windows|android|ios|web [-Graph assets/player.graph.json] [-AssetGroup main] [-VerifyInstall] [-Bundle -UpdateUrl url -PublicKey key.der]
            Without -Graph: [-Scene path] [-Texture palette.json|image.png] [-Audio bank.json|clip.wav]
  live      -Scene path [-Launch]   rebuild changed scenes only
  serve     -Project DIR | -Root DIR [-Mode feed|cdn|auto|static] [-Port 6570] [-Mount [mode:]PREFIX=DIR ...]
            built-in local hot-update / CDN server (loopback by default)
  asset     ensure|verify|resolve|refs|pin|rename|move ...  stable GUID sidecars and refactor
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
    Invoke-BeProcess -FilePath (Get-Wang) -ArgumentList $WangArgs -TimeoutSeconds 600
}

if ($args.Count -eq 0) { Write-Help; exit 0 }
$cmd = [string]$args[0]
$rest = if ($args.Count -gt 1) { @($args[1..($args.Count - 1)]) } else { @() }
. (Join-Path $PSScriptRoot "wang.ps1")

switch ($cmd) {
    'help' { Write-Help }
    'status' {
        Write-Output 'backend status:'
        Write-Output '  soft: implemented'
        Write-Output '  vulkan: partial (local GPU verified; cross platform blocked)'
        Write-Output '  native players: Win32/OpenGL and Android/GLES3; iOS Metal source export only'
        Write-Output '  webgpu: HTML player (WebGPU required, no software fallback)'
        Write-Output '  wechat / douyin: tools/mini-game.ps1 -Platform wechat|douyin -Project <path> (local demo2d gameplay export, no active emitters; docs/mini-games.md)'
    }
    'check' { Invoke-Wang @('check', 'src/main.wang') }
    'build' {
        $b = Invoke-BeBuildBin -Wang (Get-Wang) -Entry (Join-Path $root 'src/main.wang') -OutDir (Join-Path $root 'build/be-cli') `
            -ExtraArgs (@('--backend','native','--no-plugins') + $rest) -Root $root
        $b.Lines | ForEach-Object { Write-Output $_ }
        Write-Output "ok: $($b.Exe.FullName)  $([math]::Round($b.Bytes / 1MB, 2)) MB  $(if ($b.Cached) { 'cached' } else { 'compiled' })  $($b.ElapsedMs) ms"
    }
    'test' { & "$root/scripts/test.ps1" }
    'render' { Invoke-Wang (@('run', 'src/DemoCube.wang') + $rest) }
    'shots' { Invoke-Wang @('run', 'src/main.wang', '--', 'shots') }
    'project' { & pwsh -NoProfile -File "$PSScriptRoot/templates.ps1" @rest; exit $LASTEXITCODE }
    'verify-project' { & pwsh -NoProfile -File "$PSScriptRoot/verify-project-build.ps1" @rest; exit $LASTEXITCODE }
    'player' { & pwsh -NoProfile -File "$PSScriptRoot/player.ps1" @rest; exit $LASTEXITCODE }
    'live' { & pwsh -NoProfile -File "$PSScriptRoot/live-scene.ps1" @rest; exit $LASTEXITCODE }
    'serve' { & "$PSScriptRoot/hot-server.ps1" -CliArgs $rest; exit $LASTEXITCODE }
    'asset' { & pwsh -NoProfile -File "$root/tools/be.ps1" asset @rest; exit $LASTEXITCODE }
    'pack' { & (Join-Path $root 'scripts/pack.ps1') }
    'doctor' {
        Write-Output "pwsh=$($PSVersionTable.PSVersion.ToString())"
        try { Write-Output "wang=True ($(Get-Wang))" }
        catch { Write-Output "wang=False ($_)" }
        foreach ($tool in 'java','adb','xcodebuild','xcodegen','wix','openspec') {
            "$tool=$((Get-Command $tool -ErrorAction SilentlyContinue | Select-Object -First 1).Source)"
        }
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
