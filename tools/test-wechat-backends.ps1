#requires -Version 7.5
# WeChat mini-game packaging validation: WebGL2 and iOS Metal (iPhone only).
# AppID and CLI token come from parameters/environment, never from the repo.
param(
    [string]$AppId = $env:BE_WECHAT_APPID,
    [string]$CliToken = $env:WECHAT_DEVTOOLS_CLI_TOKEN,
    [string]$Project = '',
    [string]$Cli = '/Applications/wechatwebdevtools.app/Contents/MacOS/cli',
    [switch]$AllowPhonePreview
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (!$AppId -or !$CliToken) { throw 'Set BE_WECHAT_APPID and WECHAT_DEVTOOLS_CLI_TOKEN' }
if (!(Test-Path -LiteralPath $Cli -PathType Leaf)) { throw "WeChat CLI missing: $Cli" }
$env:DEVELOPER_DIR = '/Applications/Xcode.app/Contents/Developer'
$work = Join-Path $root "build/wechat-backends/$([guid]::NewGuid().ToString('N'))"
[void][IO.Directory]::CreateDirectory($work)
$env:WECHAT_DEVTOOLS_CLI_TOKEN = $CliToken
Push-Location $root
try {
    if (!$Project) {
        $Project = Join-Path $work 'proj'
        $null = & "$PSScriptRoot/templates.ps1" -Action Create -Id demo2d -ScenePreset gameplay -Project $Project 2>&1
        if ($LASTEXITCODE) { throw 'Disposable demo2d project creation failed' }
    }
    # Close stale DevTools windows before testing so old packages cannot be
    # mistaken for the fresh export. No auto-preview by default (avoids pushing
    # a QR / syncing the mini-game to the user's phone).
    $null = & $Cli quit --port 9420 2>&1
    Start-Sleep -Seconds 2
    # Compile-check the direct Metal MSL shader for iOS before packaging.
    $msl = Join-Path $work 'metal.metal'
    $air = Join-Path $work 'metal.air'
    $lib = Join-Path $work 'metal.metallib'
    node -e "process.stdout.write(require('./minigame/runtime/metal.js').MSL)" > $msl
    $sdk = & xcrun --sdk iphonesimulator --show-sdk-path
    $null = & xcrun -sdk iphonesimulator metal '-std=ios-metal1.2' -c $msl -o $air 2>&1
    if ($LASTEXITCODE) { throw 'WeChat iOS Metal MSL compile failed' }
    $null = & xcrun -sdk iphonesimulator metallib $air -o $lib 2>&1
    if ($LASTEXITCODE) { throw 'WeChat iOS Metal metallib failed' }
    $results = [ordered]@{}
    foreach ($backend in 'webgl2','metal') {
        $out = Join-Path $work "wechat-$backend"
        $pkg = @(& "$PSScriptRoot/mini-game.ps1" -Platform wechat -Project $Project -AppId $AppId `
            -GraphicsBackend $backend -OutDir $out) 2>&1 | ConvertFrom-Json
        if ($LASTEXITCODE -or $pkg.backend -cne $backend) {
            throw "WeChat $backend export failed: $($pkg -join ' ')"
        }
        $gameJs = Get-Content -LiteralPath (Join-Path $out 'game.js') -Raw
        if (!$gameJs.Contains("`"backend`":`"$backend`"")) { throw "Missing $backend backend policy in game.js" }
        $null = & $Cli open --project $out --port 9420 2>&1
        if ($LASTEXITCODE) { throw "WeChat CLI open failed for $backend" }
        $previewOk = $false
        if ($AllowPhonePreview) {
            $preview = @()
            for ($attempt = 1; $attempt -le 3; $attempt++) {
                $preview = @(& $Cli auto-preview --project $out --auto-preview-type mobile `
                    --info-output (Join-Path $work "preview-$backend.json") --port 9420 2>&1)
                if (!$LASTEXITCODE -and ($preview -join "`n") -match '✔ auto-preview') { $previewOk = $true; break }
                Start-Sleep -Seconds 2
            }
            if (!$previewOk) {
                throw "WeChat CLI auto-preview failed for $backend`: $($preview -join ' ')"
            }
        }
        $validator = if ($backend -eq 'webgl2') { 'test-wechat-webgl2-runtime.mjs' }
                     else { 'test-wechat-package-runtime.mjs' }
        $runtime = @(& node "$PSScriptRoot/$validator" $out 2>&1) -join "`n"
        if ($LASTEXITCODE -or $runtime -notmatch '"ok":true') {
            throw "WeChat $backend package runtime failed: $runtime"
        }
        if ($backend -eq 'metal') {
            $sim = @(& node "$PSScriptRoot/test-wechat-webgl2-runtime.mjs" $out --simulator-fallback 2>&1) -join "`n"
            if ($LASTEXITCODE -or $sim -notmatch '"ok":true') {
                throw "WeChat metal package failed simulator fallback: $sim"
            }
            $results['simulatorFallback'] = ($sim -replace "`n", ' ')
        }
        $results[$backend] = [ordered]@{
            sha256 = $pkg.sha256; bytes = $pkg.bytes; files = $pkg.files;
            autoPreview = $previewOk; infoOutput = "preview-$backend.json";
            runtime = ($runtime -replace "`n", ' ');
        }
    }
    [ordered]@{
        ok = $true
        webgl2 = $results.webgl2
        iosMetal = $results.metal
        simulatorFallback = $results.simulatorFallback
        iphoneOnly = $true
        metalMslMetallibBytes = (Get-Item -LiteralPath $lib).Length
    } | ConvertTo-Json -Depth 5 -Compress
} finally {
    Pop-Location
}
