#requires -Version 7.5
# A fully local reference game, already built by templates.ps1 -Action Build.
param([Parameter(Mandatory)][string]$Project,
      [ValidateSet('wgl','d3d12')][string]$GraphicsBackend='wgl')
$ErrorActionPreference='Stop'
$Project=(Get-Item -LiteralPath $Project).FullName
$app=& "$PSScriptRoot/check-profiles.ps1" -Project $Project -GraphicsBackend $GraphicsBackend
$other=if ($GraphicsBackend -eq 'd3d12') { 'wgl' } else { 'd3d12' }
try {
    & "$PSScriptRoot/check-profiles.ps1" -Project $Project -GraphicsBackend $other
    throw "Wrong-backend capability accepted: $other"
} catch {
    if ($_.Exception.Message -notlike 'Preview graphics backend mismatch:*') { throw }
}
. "$PSScriptRoot/renderer-probe.ps1"
$exe="$Project/build/player/Game.exe"
$root=[IO.Path]::GetFullPath("$PSScriptRoot/../..")
$dir=[IO.Directory]::CreateDirectory("$root/build/windows/profiles/$([guid]::NewGuid().ToString('N'))").FullName
$profiles=[IO.Directory]::CreateDirectory("$dir/本地 存档").FullName
$settings=Get-Content -LiteralPath "$Project/game.settings.json" -Raw | ConvertFrom-Json
$frameWidth,$frameHeight=if ($settings.width -lt $settings.height) { 540,960 } else { 960,540 }
$frame=[byte[]]::new($frameWidth*$frameHeight*4)
$metrics=[Collections.Generic.List[object]]::new()
$children=[Collections.Generic.List[object]]::new()
$renderers=[Collections.Generic.List[object]]::new()
$Game=$true
. "$PSScriptRoot/read-frame.ps1"
function Run-Player([string[]]$Options) {
    $start=[Diagnostics.ProcessStartInfo]::new($exe)
    $start.UseShellExecute=$false
    $start.WindowStyle='Hidden'
    $start.CreateNoWindow=$true
    $start.RedirectStandardInput=$true
    $start.RedirectStandardOutput=$true
    $start.RedirectStandardError=$true
    $start.Environment['LOCALAPPDATA']=$dir
    $start.ArgumentList.Add('--verify')
    foreach ($arg in $Options) { $start.ArgumentList.Add($arg) }
    $process=[Diagnostics.Process]::Start($start)
    $account=if ($Options.Count) { $Options[1] } else { 'default' }
    $item=@{Process=$process;Account=$account;Log=$process.StandardError.ReadToEndAsync()}
    $children.Add($item)
    return $process
}
function Start-Account([string]$Id) {
    return Run-Player @('--player-id',$Id,'--profile-root',$profiles)
}
function Test-Refusal([string]$Name,[string[]]$Options) {
    $bad=Run-Player $Options
    if (!$bad.WaitForExit(5000) -or $bad.ExitCode -ne 12) { throw "Player did not reject $Name" }
}
function Stop-Account($Process) {
    $Process.StandardInput.Close()
    if (!$Process.WaitForExit(10000) -or $Process.ExitCode) { throw "Save failed: $($Process.Id)" }
    $item=$children.Find([Predicate[object]]{param($entry) $entry.Process -eq $Process})
    $renderer=Get-PlayerRenderer -Log $item.Log.GetAwaiter().GetResult() -GraphicsBackend $GraphicsBackend
    $renderers.Add([ordered]@{pid=$Process.Id;account=$item.Account;backend=$renderer.Backend;adapter=$renderer.Adapter})
}
function Assert-Metadata([string]$Id,[int]$Revision,[int]$ProcessId) {
    $entry=Get-Content -Raw -LiteralPath "$profiles/$app/$Id/player.json" | ConvertFrom-Json
    if ($entry.applicationId -cne $app -or $entry.playerId -cne $Id -or $entry.format -cne 'be.profile/1' -or
        $entry.revision -ne $Revision -or $entry.pid -ne $ProcessId) { throw "Unexpected player metadata: $Id" }
}
try {
    $proc=Run-Player @()
    $initial=Read-Frame 'default' 0
    Stop-Account $proc
    if ([IO.Directory]::Exists("$profiles/$app")) { throw 'Unrequested profile' }
    $one=Start-Account 'p1'
    $two=Start-Account 'p2'
    foreach ($pair in @(@($one,'p1',68),@($two,'p2',65))) {
        $proc,$id,$key=$pair
        if ((Read-Frame "$id-first" 0) -ne $initial) { throw 'Unexpected fresh session' }
        Assert-Metadata $id 0 $proc.Id
        $null=Read-Frame "$id-focus" 65
        $null=Read-Frame "$id-key" -VirtualKey $key -Press
        $null=Read-Frame "$id-step" -ElapsedNs 133333334
    }
    $proc=$one
    $east=Read-Frame 'p1-east' -ElapsedNs 0 -Png
    $proc=$two
    $west=Read-Frame 'p2-west' -ElapsedNs 0 -Png
    if ($east -eq $west -or $east -eq $initial -or $west -eq $initial) { throw 'Input did not produce distinct GPU frames' }
    $opts=@('--player-id','p1','--profile-root',$profiles)
    Test-Refusal 'duplicate' $opts
    Test-Refusal 'invalid player' @('--player-id','p3','--profile-root',$profiles)
    Test-Refusal 'unexpected switch' ($opts+'--preview')
    Test-Refusal 'relative root' @('--player-id','p1','--profile-root','.')
    Test-Refusal 'missing root' @('--player-id','p1','--profile-root',"$profiles/no-such-dir")
    Stop-Account $one
    Assert-Metadata 'p1' 1 0
    Assert-Metadata 'p2' 0 $two.Id
    $proc=$two
    if ((Read-Frame 'p2-alive') -ne $west) { throw 'Closing p1 affected p2' }
    Stop-Account $two
    Assert-Metadata 'p2' 1 0
    $state="$profiles/$app/p1/state.bin"
    $original=[IO.File]::ReadAllBytes($state)
    [IO.File]::Copy("$profiles/$app/p2/state.bin",$state,$true)
    Test-Refusal 'foreign account' $opts
    $damaged=$original.Clone()
    $damaged[-1]=$damaged[-1] -bxor 1
    [IO.File]::WriteAllBytes($state,$damaged)
    Test-Refusal 'corrupt state' $opts
    if ([Convert]::ToBase64String([IO.File]::ReadAllBytes($state)) -cne [Convert]::ToBase64String($damaged)) {
        throw 'Refusal modified the damaged save'
    }
    [IO.File]::WriteAllBytes($state,$original)
    $one=Start-Account 'p1'
    $two=Start-Account 'p2'
    $proc=$one
    if ((Read-Frame 'p1-restore' 0 -Png) -ne $east) { throw 'p1 restoration changed visible state' }
    $proc=$two
    if ((Read-Frame 'p2-restore' 0 -Png) -ne $west) { throw 'p2 restoration changed visible state' }
    $key=[Security.Cryptography.ECDsa]::Create([Security.Cryptography.ECCurve+NamedCurves]::nistP256)
    try {
        [IO.File]::WriteAllBytes("$dir/key.der",$key.ExportSubjectPublicKeyInfo())
        & "$root/tools/publish-bundle.ps1" -Project $Project -OutDir "$dir/feed" -Signer $key -Version 1 -CookCache "$dir/cook"
    } finally { $key.Dispose() }
    $cache="$profiles/$app/p1/BlackEngine/Games/$app/BEP1"
    & "$Project/build/native-windows/update-bundle.ps1" -Cache $cache -PublicKey "$dir/key.der" -AssetGroup night -Bucket 0 -SourceDir "$dir/feed"
    $proc=$one
    $night=Read-Frame 'p1-night' -ElapsedNs 0 -Png
    $proc=$two
    if ($night -eq $east -or (Read-Frame 'p2-day') -ne $west) { throw 'Bundle cache not isolated' }
    Stop-Account $two
    Stop-Account $one
    Assert-Metadata 'p1' 2 0
    Assert-Metadata 'p2' 2 0
    $proc=Start-Account 'p1'
    if ((Read-Frame 'p1-offline' 0) -ne $night) { throw 'Updated p1 did not resume offline' }
    Stop-Account $proc
    Assert-Metadata 'p1' 3 0
    if ($renderers.Count -ne 6) { throw 'Expected a verified renderer on every successful player process' }
    "Profiles passed applicationId=$app graphics=$GraphicsBackend evidence=$dir"
} finally {
    foreach ($item in $children) {
        $p=$item.Process
        if (!$p.HasExited) { $p.Kill(); $p.WaitForExit() }
        $item.Log.GetAwaiter().GetResult() | Set-Content -LiteralPath "$dir/$($p.Id).log"
        $p.Dispose()
    }
    $metrics | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath "$dir/profiles.json"
    $renderers | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath "$dir/renderers.json"
}
