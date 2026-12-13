#requires -Version 7.5
# Co-install two trusted sample projects on the default MuMu instance. Never downgrade or uninstall.
param(
    [string]$Garden = "$PSScriptRoot/../../build/garden",
    [string]$Islands = "$PSScriptRoot/../../build/islands",
    [switch]$ReuseBase,
    [switch]$VerifyExisting
)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path "$PSScriptRoot/../..").Path
$out = [IO.Directory]::CreateDirectory("$root/build/android-identity").FullName
$gardenId = 'com.neko233.samples.garden'
$islandsId = 'com.neko233.samples.islands'
$evidence = "$root/build/android-projects"
$verify = "$PSScriptRoot/verify-mumu.ps1"
function Read-Report([string]$Path) {
    $report = Get-Content -LiteralPath "$Path/report.json" -Raw | ConvertFrom-Json
    if (!$report.identity -or $report.installedSha256 -ne $report.sha256 -or !$report.visiblePixels) {
        throw "Missing device evidence at $Path"
    }
    return $report
}
function Save-Report([string]$Id,[string]$Path) {
    [void][IO.Directory]::CreateDirectory($Path)
    foreach ($file in 'mumu.png','report.json') {
        Copy-Item -LiteralPath "$evidence/$Id/$file" -Destination $Path
    }
}
function Check-Install([string]$Id,[string]$Name,[int]$Build,[bool]$Sprites) {
    $version = $Build -eq 1 ? '1.0.0' : '1.0.1'
    $test = @{
        Package=$Id; Label=$Name; VersionCode=$Build; VersionName=$version
        Sprites=$Sprites; Game=$true; Installed=$true; EvidenceDir="$out/reopen-$Name"
    }
    & $verify @test > "$out/reopen-$Name.log"
    return Read-Report "$out/reopen-$Name"
}
if (!$VerifyExisting) {
    if (Test-Path -LiteralPath "$out/coexistence.json") {
        throw 'Previous upgrade evidence found. Use -VerifyExisting instead of downgrading or deleting a sample.'
    }
    foreach ($dir in $Garden,$Islands) {
        $identity = & "$root/tools/player-identity.ps1" -Project $dir
        $expected = $dir -eq $Garden ? $gardenId : $islandsId
        if ($identity.applicationId -cne $expected -or $identity.version -cne '1.0.0' -or $identity.build -ne 1) {
            throw 'Expected original garden and islands test projects at 1.0.0 (1)'
        }
    }
    if (!$ReuseBase) {
        & "$root/tools/player.ps1" android -Project $Garden -OutDir "$out/garden-1" -VerifyInstall > "$out/garden-1.log"
        & "$root/tools/player.ps1" android -Project $Islands -VerifyInstall > "$out/islands.log"
    }
    Save-Report $gardenId "$out/garden-1"
    Save-Report $islandsId "$out/islands-1"
    $base = Read-Report "$out/garden-1"
    if ($base.identity.build -ne 1 -or !$base.sprites -or $base.sha256 -ne (Get-FileHash "$out/garden-1/blackengine-game.apk").Hash) {
        throw 'Garden 1.0.0 evidence missing'
    }
    # Actual private copy; not a link or mutation of the project consumed by other platforms.
    if (Get-ChildItem -LiteralPath $Garden -Recurse -Force -Attributes ReparsePoint) { throw 'Unexpected linked source' }
    $copy = Join-Path $out ('moved-' + [IO.Path]::GetRandomFileName())
    Copy-Item -LiteralPath $Garden -Destination $copy -Recurse
    $settings = Get-Content -LiteralPath "$copy/player.settings.json" -Raw | ConvertFrom-Json
    $settings.version='1.0.1'
    $settings.build=2
    $settings | ConvertTo-Json | Set-Content -LiteralPath "$copy/player.settings.json" -Encoding utf8NoBOM
    & "$root/tools/player.ps1" android -Project $copy -VerifyInstall > "$out/garden-2.log"
    Save-Report $gardenId "$out/garden-2"
}
$first = Read-Report "$out/garden-1"
$other = Read-Report "$out/islands-1"
$upgrade = Read-Report "$out/garden-2"
if ($first.identity.uid -eq $other.identity.uid -or $first.identity.storage -eq $other.identity.storage -or
    $first.device -ne $other.device -or $first.device -ne $upgrade.device -or
    $first.sha256 -eq $upgrade.sha256 -or $first.identity.version -cne '1.0.0' -or
    $first.identity.applicationId -cne $gardenId -or $other.identity.applicationId -cne $islandsId -or
    $upgrade.identity.applicationId -cne $gardenId -or $upgrade.identity.build -ne 2 -or
    $first.identity.uid -ne $upgrade.identity.uid -or $first.identity.storage -cne $upgrade.identity.storage -or
    !$upgrade.identity.restored -or $upgrade.identity.firstBuild -ne 1) {
    throw 'Installation or app-private storage did not remain isolated through the upgrade'
}
if ($VerifyExisting) {
    # A same-version player rebuild changes bytes, not identity. Preserve the original
    # dual-install proof, cross-check the lineage and compare against the latest installed reports.
    $out = [IO.Directory]::CreateDirectory("$out/current").FullName
    $lastGarden = Read-Report "$evidence/$gardenId"
    $lastIslands = Read-Report "$evidence/$islandsId"
    foreach ($pair in @(@($upgrade,$lastGarden),@($other,$lastIslands))) {
        $old,$new = $pair
        foreach ($field in 'uid','applicationId','version','build','storage','firstBuild','title') {
            if ($old.identity.$field -cne $new.identity.$field) { throw "Changed install identity: $field" }
        }
    }
    $upgrade = $lastGarden
    $other = $lastIslands
}
# Fail identity mismatches before even resolving the emulator. Never install an unexpected app.
foreach ($field in 'Package','Label','VersionName','VersionCode') {
    $negative = @{
        Package=$gardenId; Label='garden'; VersionCode=2; VersionName='1.0.1'; Installed=$true
        Game=$true; Sprites=$true; Apk="$root/dist/projects/$gardenId/android/blackengine-game.apk"
        Manager="$out/no-such-manager.exe"; EvidenceDir="$out/negative"
    }
    $negative[$field] = switch ($field) {
        'Package' { $islandsId }
        'Label' { 'GARDEN' }
        'VersionName' { '1.0.0' }
        'VersionCode' { 1 }
    }
    try {
        & $verify @negative
        throw "Accepted mismatched $field"
    } catch {
        if ($_.Exception.Message -notmatch '^APK identity does not match') { throw }
    }
}
# These calls never install. They read back the installed base.apk from both sandboxes before relaunch.
$b = Check-Install $islandsId 'islands' 1 $false
$a = Check-Install $gardenId 'garden' 2 $true
foreach ($pair in @(@($upgrade,$a),@($other,$b))) {
    $old,$new = $pair
    if (!$new.launchedInstalled -or !$new.identity.restored -or $new.identity.firstBuild -ne 1 -or
        $old.sha256 -ne $new.sha256 -or $old.identity.uid -ne $new.identity.uid -or
        $old.identity.storage -cne $new.identity.storage -or $old.device -ne $new.device) {
        throw 'Relaunch did not preserve APK, package UID or original storage'
    }
}
@($first,$upgrade,$other,$a,$b) | Select-Object identity,sha256,device,processId,launchedInstalled,readbacks |
    ConvertTo-Json -Depth 5 | Set-Content "$out/coexistence.json" -Encoding utf8NoBOM
"Android verified: garden 1.0.0 -> 1.0.1 uid=$($a.identity.uid), islands 1.0.0 uid=$($b.identity.uid), both reopened and retained."
