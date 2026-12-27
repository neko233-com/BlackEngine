#requires -Version 7.5
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Project,
    [Parameter(Mandatory)][ValidateSet('apk','aab','ios',IgnoreCase=$false)][string]$Format,
    [ValidateSet('default','disabled','low','medium','high')][string]$StripLevel='default'
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/export-staging.ps1"

function Require-Entry([string]$name,[bool]$present=$true) {
    $item=$archive.GetEntry($name)
    if (($null -ne $item) -ne $present -or ($present -and !$item.Length)) {
        throw "Unexpected package content: $name"
    }
}
function Read-Entry([string]$name,[Text.Encoding]$encoding=[Text.Encoding]::UTF8) {
    Require-Entry $name
    $item=$archive.GetEntry($name)
    if ($item.Length -gt 16MB) { throw "Oversize package record: $name" }
    $reader=[IO.StreamReader]::new($item.Open(),$encoding,$false)
    try { $reader.ReadToEnd() } finally { $reader.Dispose() }
}
function Confirm-MobileArchive {
    $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($item in $archive.Entries) {
        if (!$seen.Add($item.FullName) -or $item.FullName -match '\.wasm$') { throw 'Duplicate or non-native package entry' }
    }
    $enabled=$null -ne $post -and $post.enabled
    if ($Format -eq 'ios') {
        $record='player-identity.json'
        $moduleRoot='Player/'
        foreach ($file in 'default.bemesh','Player.swift','Player.metal') { Require-Entry "Player/$file" }
        foreach ($file in 'Post.swift','Post.metal') { Require-Entry "Player/$file" $enabled }
        if (((Read-Entry 'project.yml') -cmatch '(?m)^\s*SWIFT_ACTIVE_COMPILATION_CONDITIONS:.*\bBE_POST\b') -ne $enabled) {
            throw 'Unexpected iOS post setting'
        }
    } else {
        $prefix=$Format -eq 'aab' ? 'base/' : ''
        $record=$prefix+'assets/player.identity.json'
        $moduleRoot=$prefix+'assets/modules/'
        foreach ($file in 'assets/base.bemesh','lib/x86_64/libblackengine.so','lib/arm64-v8a/libblackengine.so',
            'lib/x86_64/libwang_embed.so','lib/arm64-v8a/libwang_embed.so') {
            Require-Entry ($prefix+$file)
        }
        $dex=Read-Entry ($prefix ? 'base/dex/classes.dex' : 'classes.dex') ([Text.Encoding]::Latin1)
        if (!$dex.Contains('Lcom/blackengine/player/Vulkan;') -or !$dex.Contains('VULKAN_READY') -or
            $dex -cmatch 'Landroid/opengl/(GLES|EGL|GLSurfaceView)|PostProbe|android/webkit/WebView') {
            throw 'Unexpected Android player code'
        }
        $sprites=$meta.template -ceq 'demo2d'
        $particles=& "$PSScriptRoot/read-particle-settings.ps1" -Project $Project -Sprites:$sprites
        $hasParticles=$null -ne $particles -and $particles.enabled
        if ($dex.Contains('Lcom/blackengine/player/ParticleBatch;') -ne $hasParticles) { throw 'Unexpected particle player code' }
        $pipelines=@($sprites ? 'sprite' : 'player')
        if ($hasParticles) { $pipelines+='particle' }
        if ($enabled) { $pipelines+='post' }
        foreach ($pipeline in $pipelines) {
            foreach ($stage in 'vert','frag') { Require-Entry "${prefix}assets/$pipeline.$stage.spv" }
        }
        if (@($archive.Entries.FullName -match '\.(spv|glsl|vert|frag)$').Count -ne 2*$pipelines.Count) {
            throw 'Unexpected Android shader inventory'
        }
    }
    foreach ($file in 'modules.json','gameplay.pack.json','gameplay.wanglib') { Require-Entry ($moduleRoot+$file) }
    $actual=& "$PSScriptRoot/player-identity.ps1" -Identity ((Read-Entry $record) | ConvertFrom-Json -AsHashtable -DateKind String)
    foreach ($key in $identity.Keys) {
        if ([string]$actual[$key] -cne [string]$identity[$key]) { throw "Package identity mismatch: $key" }
    }
}
Invoke-LocalExport $Project $Format {
    $target=$Format -eq 'ios' ? 'ios' : 'android'
    $entry=$Format -eq 'ios' ? 'BlackEngine-iOS.zip' : "blackengine-game.$Format"
    $options=@()
    if ($Format -eq 'aab') { $options+='-AppBundle' }
    & pwsh -NoProfile -File "$PSScriptRoot/player.ps1" $target -Project $Project -OutDir $stage -StripLevel $StripLevel @options 2>&1 |
        ForEach-Object { Write-Host ([string]$_) }
    if ($LASTEXITCODE) { throw "Local $Format build failed. Check the project, SDK and build tools with tools/player.ps1 $target." }
    Check-Stage
    if (@(Get-ChildItem -LiteralPath $stage -Force).Count -ne 1) { throw 'Expected exactly one mobile output' }
    $archive=[IO.Compression.ZipFile]::OpenRead("$stage/$entry")
    try { Confirm-MobileArchive } finally { $archive.Dispose() }
    $backend=$Format -eq 'ios' ? 'metal' : 'vulkan'
    [ordered]@{platform=$Format;backend=$backend;localOnly=$true;output=$dest;entry=$entry
        applicationId=$identity.applicationId;post=$post;sha256=(Get-FileHash -LiteralPath "$stage/$entry").Hash} | ConvertTo-Json -Compress
}
