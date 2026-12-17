#requires -Version 7.7
# No ZIP, Xcode, signing or installs. Exercise the same packaging branch as pack-ios.
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../../scripts/guard.ps1"
$run=New-BeRunCache
try {
    $root=$run.FullName
    $spec=Get-Content -LiteralPath "$PSScriptRoot/project.yml" -Raw
    $stage="$PSScriptRoot/stage-fallback.ps1"
    $mesh="$root/Player/default.bemesh"
    [IO.Directory]::CreateDirectory("$root/Player")|Out-Null
    $values=[single[]]@(1,0,0,0,0,1,0,0,0,0,1,0,0,0,0,1, 0,0,-1,0,1,
                        -1,-1,0,0,0,1,16711680,0,0,0,0, 1,-1,0,0,0,1,16711680,0,0,0,0,
                        0,1,0,0,0,1,16711680,0,0,0,0)
    $data=[byte[]]::new(216)
    [Buffer]::BlockCopy($values,0,$data,0,$data.Length)
    [IO.File]::WriteAllBytes($mesh,$data)
    $options=@{Root=$root; Spec=([ref]$spec)}
    $signed=@{BaseScene=$mesh; UpdateUrl='https://example.invalid/updates'}
    if (& $stage @options -Inputs $signed -WarningAction SilentlyContinue) { throw 'Signed updates lost' }
    if (& $stage @options -Inputs @{} -WarningAction SilentlyContinue) { throw 'Accepted unbaked mesh' }
    if (& $stage @options -Inputs @{BaseScene=$mesh} -Mode Off) { throw 'Off mode staged assets' }
    try {
        $null=& $stage @options -Inputs $signed -Mode Required
        throw 'Required mode accepted incompatible settings'
    } catch { if (!$_.Exception.Message.Contains('Signed updates require')) { throw } }
    if (Test-Path -LiteralPath "$root/WebFallback") { throw 'Unexpected Web directory' }
    $enabled=& $stage @options -Inputs @{BaseScene=$mesh} -Mode Auto
    if ($enabled -ne $true -or !$spec.Contains('path: WebFallback') -or
        !(Test-Path -LiteralPath "$root/Player/WebFallback.swift")) { throw 'Fallback staging failed' }
    $site="$root/WebFallback"
    foreach ($name in 'player.mjs','webgl2.mjs','graphics.mjs','assetbundle.mjs','player.wgsl') {
        if ((Get-FileHash -LiteralPath "$site/$name").Hash -cne
            (Get-FileHash -LiteralPath "$PSScriptRoot/../../web/$name").Hash) { throw "Stale player $name" }
    }
    $hash=(Get-FileHash -LiteralPath $mesh).Hash.ToLowerInvariant()
    if ((Get-FileHash -LiteralPath "$site/base.bemesh").Hash.ToLowerInvariant() -cne $hash -or
        !(Get-Content -LiteralPath "$site/index.html" -Raw).Contains('data-base-scene="'+$hash+'"')) {
        throw 'Scene identity mismatch'
    }
    [ordered]@{metalOnly=3; rejected=1; localWeb=1; files=@(Get-ChildItem $site -File).Count;
               swiftTypechecked=$false; deviceVerified=$false} | ConvertTo-Json -Compress
} finally { Close-BeRunCache $run }
