#requires -Version 7.5
# Only package an offline clone of the validated native inputs. A random-port
# browser origin cannot share the native feed's persistent rollback floor.
param(
    [Parameter(Mandatory)][string]$Root,
    [Parameter(Mandatory)][ref]$Spec,
    [Parameter(Mandatory)][System.Collections.IDictionary]$Inputs,
    [ValidateSet('Auto','Required','Off')][string]$Mode='Auto'
)
$ErrorActionPreference='Stop'
if ($Mode -eq 'Off') { return $false }
$reason = if ($Inputs.UpdateUrl -or $Inputs.PublicKey -or $Inputs.Bundle -or (Test-Path -LiteralPath "$Root/Player/updates.json")) {
    'Signed updates require the native Metal feed'
} elseif (!$Inputs.BaseScene) {
    'A baked BE2 scene is required'
} elseif (!(Get-Command node -CommandType Application -ErrorAction SilentlyContinue)) {
    'Node.js is unavailable'
} elseif ($Inputs.Game -and !$env:BE_EMXX -and
          !($IsWindows -and [IO.File]::Exists("$PSScriptRoot/../../build/web/emsdk-4.0.23/install/emscripten/em++.py")) -and
          !(Get-Command 'em++' -ErrorAction SilentlyContinue)) {
    'Gameplay requires the local Web Emscripten toolchain'
}
if ($reason) {
    if ($Mode -eq 'Required') { throw "iOS Web fallback unavailable. $reason" }
    Write-Warning "iOS Metal only. $reason"
    return $false
}

$site = "$Root/WebFallback"
$web = @{ OutDir=$site; BaseScene="$Root/Player/default.bemesh" }
foreach ($key in 'Game','Sprites','Entry','Width','Height','IconDir','Identity','GamepadMap','Project','PostDigest') {
    if ($Inputs.ContainsKey($key)) { $web[$key]=$Inputs[$key] }
}
if ($Inputs.BaseTexture) { $web.BaseTexture="$Root/Player/default.betex" }
if ($Inputs.BaseAudio) { $web.BaseAudio="$Root/Player/default.beaudio" }
if ($Inputs.MainScene) { $web.MainScene="$Root/Player/main.bemesh" }
& "$PSScriptRoot/../pack-web.ps1" @web | Out-Host
if ([IO.File]::ReadAllText("$site/updates.json").Trim() -cne 'null') { throw 'Unexpected iOS Web update channel' }
foreach ($file in 'index.html','player.mjs','graphics.mjs','webgl2.mjs','base.bemesh') {
    if (![IO.File]::Exists("$site/$file")) { throw "Missing Web fallback asset $file" }
}
Copy-Item -LiteralPath "$PSScriptRoot/WebFallback.swift" -Destination "$Root/Player"
$anchor='    sources: [Player]'
if (!$Spec.Value.Contains($anchor)) { throw 'Missing iOS player sources' }
$Spec.Value=$Spec.Value.Replace($anchor,@'
    sources:
      - path: Player
      - path: WebFallback
        type: folder
        buildPhase: resources
'@)
return $true
