#requires -Version 7.5
# First install the two known fixtures with -VerifyInstall. -Upgrade then
# installs a project-private 1.0.1 copy of garden. Without the switch this
# test only verifies the two final installations. Never use a personal cache.
param([switch]$Upgrade,[switch]$Live)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/identity.ps1"
. "$PSScriptRoot/signed-update-probe.ps1"
$root=(Get-Item "$PSScriptRoot/../..").FullName
$run=[IO.Directory]::CreateDirectory("$root/build/windows/projects/isolation-$([guid]::NewGuid().ToString('N'))").FullName
$profileDir=[IO.Directory]::CreateDirectory("$run/profile").FullName
$msi=New-Object -ComObject WindowsInstaller.Installer
$results=[Collections.Generic.List[object]]::new()
$domainChecks=[Collections.Generic.List[object]]::new()
function Read-Game([string]$Name,[bool]$Upgraded) {
    $project="$root/build/$Name"
    $identity=& "$root/tools/player-identity.ps1" -Project $project
    if ($identity.applicationId -cne "com.neko233.samples.$Name" -or $identity.version -cne '1.0.0' -or $identity.build -ne 1) {
        throw "Expected original 1.0.0 sample: $Name"
    }
    if ($Upgraded) { $identity.version='1.0.1'; $identity.build=2 }
    $layout=Get-PlayerLayout $identity
    $proof="$root/$($layout.Evidence)/installed"
    $info=Get-Content -LiteralPath "$proof/installation.json" -Raw | ConvertFrom-Json
    $folder=Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) $layout.Install
    $exe=Join-Path $folder 'BlackEnginePlayer.exe'
    $link=Join-Path ([Environment]::GetFolderPath('Programs')) $layout.Link
    $shortcut=(New-Object -ComObject WScript.Shell).CreateShortcut($link)
    $reg=Get-ItemProperty -LiteralPath ('HKCU:\'+$layout.Registry)
    if ($reg.Id -cne $layout.Id -or $reg.Version -cne $layout.Version -or $reg.Build -ne [string]$layout.Build -or
        $info.cache -cne $layout.Cache -or $info.exe -ne $exe -or $shortcut.TargetPath -ne $exe -or $info.shortcut -ne $link -or
        [guid]$info.upgradeCode -ne [guid]$layout.Upgrade -or $msi.ProductState($info.productCode) -ne 5 -or
        (Get-FileHash -LiteralPath $exe).Hash -ne $info.exeSHA256) { throw "Unexpected install: $Name" }
    $frames=Get-Content -LiteralPath "$proof/frames.json" -Raw | ConvertFrom-Json
    $day=($frames | Where-Object tag -eq 'base').sha256
    $night=($frames | Where-Object tag -Match '^(game|sprites)-offline$').sha256
    if (!$day -or !$night -or $day -eq $night) { throw "Missing control readbacks: $Name" }
    [ordered]@{
        Name=$Name; Project=$project; Folder=$folder; Cache=(Join-Path $profileDir $layout.Cache); Proof=$proof
        Exe=$exe; Link=$link; Key="$run/$Name.der"; Feed="$run/$Name-feed"; Info=$info; Day=$day; Night=$night
    }
}
function Snapshot($Game) {
    $hashes=[ordered]@{}
    $files=@(Get-ChildItem -LiteralPath $Game.Folder,$Game.Cache -Recurse -Force -File)
    $files+=Get-Item -LiteralPath $Game.Link
    foreach ($file in $files | Sort-Object FullName) {
        $hashes[$file.FullName]=(Get-FileHash -LiteralPath $file.FullName).Hash
    }
    return $hashes | ConvertTo-Json
}
function Invoke-InstalledUpdater($Game,[string]$Which,[switch]$Offline) {
    $start=[Diagnostics.ProcessStartInfo]::new("$PSHOME/pwsh.exe")
    $start.Environment['LOCALAPPDATA']=$profileDir
    $start.UseShellExecute=$false
    $start.CreateNoWindow=$true
    $start.RedirectStandardOutput=$true
    $options=@('-NoProfile','-File',"$($Game.Folder)/update-$Which.ps1",'-PublicKey',$Game.Key)
    if ($Offline) { $options+='-Offline' } else { $options+=@('-SourceDir',$Game.Feed) }
    if ($Which -eq 'bundle') { $options+=@('-Bucket','0','-AssetGroup','night') }
    foreach ($arg in $options) { $start.ArgumentList.Add($arg) }
    $proc=[Diagnostics.Process]::Start($start)
    try {
        $output=$proc.StandardOutput.ReadToEndAsync()
        if (!$proc.WaitForExit(60000)) { $proc.Kill(); throw 'Timed out waiting for updater' }
        $line=$output.GetAwaiter().GetResult().Trim()
        if ($proc.ExitCode -or !$line) { throw "Updater failed for $($Game.Name) $Which" }
        "$($Game.Name) $Which offline=$Offline $line"
    } finally { $proc.Dispose() }
}
function Read-Gpu($Game,[string]$Tag,[bool]$Night,[string]$Profile=$profileDir) {
    $start=[Diagnostics.ProcessStartInfo]::new($Game.Exe,'--verify')
    $start.Environment['LOCALAPPDATA']=$Profile
    $start.WorkingDirectory=$Game.Folder
    $start.UseShellExecute=$false
    $start.RedirectStandardInput=$start.RedirectStandardOutput=$start.RedirectStandardError=$true
    $proc=[Diagnostics.Process]::Start($start)
    try {
        $log=$proc.StandardError.ReadToEndAsync()
        $proc.StandardInput.Close()
        $pixels=[byte[]]::new(960*540*4)
        $read=$proc.StandardOutput.BaseStream.ReadExactlyAsync($pixels,0,$pixels.Length,[Threading.CancellationToken]::None)
        if (!$read.AsTask().Wait(30000) -or !$proc.WaitForExit(5000)) { $proc.Kill(); throw 'WGL timeout' }
        $trace=$log.GetAwaiter().GetResult()
        $trace | Set-Content -LiteralPath "$run/$Tag.txt"
        $hash=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($pixels))
        $expected=if ($Night) { $Game.Night } else { $Game.Day }
        if ($proc.ExitCode -or $hash -ne $expected -or $trace -notmatch "BE4 commits=$([int]$Night)\b") {
            throw "Unexpected GPU frame: $Tag"
        }
        $results.Add([ordered]@{tag=$Tag;pid=$proc.Id;night=$Night;sha256=$hash})
    } finally { $proc.Dispose() }
}
$garden=Read-Game garden (!$Upgrade)
$islands=Read-Game islands $false
if ($Live) {
    # Live writes a fresh, ephemeral session, never a persistent game cache.
    $session=[guid]::NewGuid()
    $liveDir="$root/build/graph-preview/$($session.ToString('N'))"
    & "$PSHOME/pwsh.exe" -NoProfile -File "$root/tools/live-graph.ps1" -Project $garden.Project -Session $session -AssetGroup night -MaxCommits 1 -CookCache "$run/cook"
    if ($LASTEXITCODE) { throw 'Live release failed' }
    $local=@{ Cache="$liveDir/BlackEngine/Player"; AssetGroup='night'; PublicKey="$liveDir/public.der"; Offline=$true }
    Assert-DomainRejected {
        & "$root/tools/update-bundle.ps1" @local -ApplicationId $islands.Info.applicationId
    } 'BE4 signature rejected'
    & "$root/tools/update-bundle.ps1" @local -ApplicationId $garden.Info.applicationId
    & "$PSHOME/pwsh.exe" -NoProfile -File "$root/tools/player.ps1" windows -Project $garden.Project -OutDir "$liveDir/native" -PreviewOnly
    if ($LASTEXITCODE) { throw 'Live player compilation failed' }
    $liveGame=@{
        Folder="$liveDir/native"; Exe="$liveDir/native/LivePlayer.exe"
        Day=$garden.Day; Night=$garden.Night
    }
    Read-Gpu $liveGame 'live-day' $false $profileDir
    Read-Gpu $liveGame 'live-night' $true $liveDir
    . "$PSScriptRoot/live-settings-probe.ps1"
    Test-LiveEdits $garden $liveGame.Exe
}
Read-Gpu $garden 'garden-day' $false
Read-Gpu $islands 'islands-day' $false
& "$root/tools/cook-scene.ps1" -Scene "$root/assets/player.scene.json" -OutFile "$run/scene.bemesh"
& "$root/tools/cook-texture.ps1" -Texture "$root/assets/sprites.png" -OutFile "$run/image.betex"
& "$root/tools/cook-audio.ps1" -OutFile "$run/audio.beaudio"
# Intentionally share one ephemeral key: no rejection can be attributed to
# different publishers, algorithms, asset bytes or hashes.
$signer=[Security.Cryptography.ECDsa]::Create([Security.Cryptography.ECCurve+NamedCurves]::nistP256)
try {
    foreach ($game in $garden,$islands) {
        [IO.File]::WriteAllBytes($game.Key,$signer.ExportSubjectPublicKeyInfo())
        & "$root/tools/publish-bundle.ps1" -Project $game.Project -OutDir $game.Feed -Signer $signer -Version 1 -CookCache "$run/cook"
        & "$root/tools/publish-player.ps1" -ApplicationId $game.Info.applicationId -Rgb 19A8DD -OutDir $game.Feed -Signer $signer -Version 1
        Invoke-InstalledUpdater $game player
        Invoke-InstalledUpdater $game bundle
        foreach ($record in 'accepted.be1','active.rgb.txt','bundle/accepted.be4','active.bepack') {
            if (![IO.File]::Exists("$($game.Cache)/$record")) { throw "Missing default-cache file $record" }
        }
        Read-Gpu $game "$($game.Name)-night" $true
        $other=if ($game.Name -eq 'garden') { $islands } else { $garden }
        Test-ProjectDomain $game $other.Info.applicationId $signer
        Read-Gpu $game "$($game.Name)-signed-followup" $true
        if ($game.Name -eq 'garden') {
            if ([IO.Directory]::Exists($islands.Cache)) { throw 'First game wrote into second cache' }
            Read-Gpu $islands 'islands-before-update' $false
        }
    }
} finally { $signer.Dispose() }
$before=Snapshot $islands
$before | Set-Content -LiteralPath "$run/islands-before.json"
$old=$garden.Info
if ($Upgrade) {
    $copy=[IO.Directory]::CreateDirectory("$run/moved-garden").FullName
    foreach ($part in 'assets','src','tests','wang.toml','blackengine.project.json','game.settings.json') {
        Copy-Item -LiteralPath "$($garden.Project)/$part" -Destination $copy -Recurse
    }
    $manifest=Get-Content -LiteralPath "$($garden.Project)/player.settings.json" -Raw | ConvertFrom-Json
    $manifest.version='1.0.1'; $manifest.build=2
    $manifest | ConvertTo-Json | Set-Content -LiteralPath "$copy/player.settings.json"
    & "$PSHOME/pwsh.exe" -NoProfile -File "$root/tools/player.ps1" windows -Project $copy -VerifyInstall 2>&1 |
        Tee-Object -FilePath "$run/upgrade.log" | Select-Object -Last 4
    if ($LASTEXITCODE) { throw "Upgrade failed; see $run/upgrade.log" }
    $garden=Read-Game garden $true
    if ($old.productCode -eq $garden.Info.productCode -or $old.upgradeCode -ne $garden.Info.upgradeCode -or
        $msi.ProductState($old.productCode) -eq 5) { throw 'MSI did not replace the original product' }
}
Read-Gpu $garden 'garden-retained' $true
# Recover the first game's derived file offline using the installed updater
# without specifying -Cache. No command is allowed to modify islands.
[IO.File]::Move("$($garden.Cache)/active.bepack","$run/saved.bepack")
# A valid pack placed in the old, unscoped namespace must be invisible.
$legacy=Split-Path $garden.Cache
[IO.File]::Copy("$run/saved.bepack","$legacy/active.bepack")
[IO.File]::WriteAllText("$legacy/accepted.be1","unscoped")
Read-Gpu $garden 'garden-ignore-legacy' $false
Invoke-InstalledUpdater $garden bundle -Offline
Invoke-InstalledUpdater $garden player -Offline
if ([IO.File]::ReadAllText("$legacy/accepted.be1") -cne 'unscoped' -or
    (Get-FileHash "$legacy/active.bepack").Hash -ne (Get-FileHash "$run/saved.bepack").Hash) { throw 'Legacy cache was changed' }
Read-Gpu $garden 'garden-repaired' $true
$again=Read-Game islands $false
Read-Gpu $again 'islands-retained' $true
$after=Snapshot $again
$after | Set-Content -LiteralPath "$run/islands-after.json"
if ($before -cne $after -or $again.Info.productCode -ne $islands.Info.productCode -or
    (Test-Path -LiteralPath "$profileDir/BlackEngine/Player")) { throw 'Player isolation regression' }
[ordered]@{
    upgrade=[bool]$Upgrade; original=$old; garden=$garden.Info; islands=$islands.Info
    unchanged=$true; readbacks=$results; signatureChecks=$domainChecks
} | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath "$run/isolation.json"
"Installed games verified; readbacks=$($results.Count) evidence=$run"
