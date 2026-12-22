#requires -Version 7.7
param([ValidatePattern('^127\.0\.0\.1:[0-9]{1,5}$')][string]$Loopback)
$ErrorActionPreference='Stop'
$engine=Split-Path $PSScriptRoot
. "$engine/scripts/guard.ps1"
if (!$Loopback) {
    $run=New-BeRunCache
    try {
        $build=Invoke-BeBuildBin -Wang (Get-Wang) -Entry "$engine/tests/BootstrapOverlap.wang" -Root $engine -RequireOwnership -ExtraArgs @('--backend','native','--no-plugins') -OutDir "$($run.FullName)/bin" -TimeoutSeconds 100 -SlotWaitSeconds 30
        Push-Location -LiteralPath $run.FullName
        try { Invoke-BeProcess $build.Exe.FullName @([Environment]::ProcessPath,$PSCommandPath) 35 -SlotWaitSeconds 30 }
        finally {Pop-Location}
    } finally {Close-BeRunCache $run}
    return
}

# This branch runs in the probe's disposable child. Never touch a global
# installer, user toolchain, system trust settings or external mirror.
$base=$PWD.Path
if ((Split-Path $base) -cne (Get-BeCacheRoot) -or (Split-Path $base -Leaf) -cnotmatch '^run-[0-9a-f]{32}$' -or
    ![IO.File]::Exists("$base/.be-owner")) {throw 'A guarded bootstrap fixture is required'}
. "$PSScriptRoot/resolve-gui.ps1"
. "$PSScriptRoot/bootstrap/runtime.ps1"
$entry="$PSScriptRoot/bootstrap.ps1"
$editor="$engine/editor"
$target=Get-BeBootstrapTarget
$pin=Read-BeGuiPin ([IO.File]::ReadAllText("$editor/wang.toml")) ([IO.File]::ReadAllText("$editor/wang.lock"))
$mirror=[IO.Directory]::CreateDirectory("$base/local").FullName
$gui=[IO.Directory]::CreateDirectory("$base/gui").FullName
$root=[IO.Directory]::CreateDirectory("$base/cache").FullName
$bundle=[IO.Directory]::CreateDirectory("$base/new").FullName
$oldBundle=[IO.Directory]::CreateDirectory("$base/old").FullName
# Tiny structural stand-ins only. Bootstrap never runs the compiler or GUI.
foreach ($file in 'wang.toml','src/gui.wang','fonts/private/manifest.json','fonts/private/NotoSansSC-Regular.ttf','fonts/private/NotoSerifSC-Regular.ttf'){
    $null=[IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName("$gui/$file"))
    [IO.File]::WriteAllText("$gui/$file","fixture $file")
}
$archive=Get-BeRuntimeAsset 'gui' $target $pin
$exe=Get-BeRuntimeAsset 'wang' $target $pin
[IO.Compression.ZipFile]::CreateFromDirectory($gui,"$mirror/$archive")
[IO.File]::Copy((Get-BeBuiltExecutable "$base/bin").FullName,"$mirror/$exe")
$meta=[ordered]@{
    schema='be.desktop/1';target=$target;release='0.0.1'
    gui=@{file=$archive;git=$pin.Git;tag=$pin.Tag;commit=$pin.Commit;tree=Get-BeGuiTreeHash $gui}
    wang=@{file=$exe}
}
foreach ($asset in $meta.gui,$meta.wang) {
    $file=Join-Path $mirror $asset.file
    $asset.bytes=([IO.FileInfo]$file).Length
    $asset.sha256=Get-BeRuntimeHash $file
}
[IO.File]::WriteAllText("$oldBundle/runtime.json",($meta|ConvertTo-Json -Compress))
$meta.release='0.0.2'
[IO.File]::WriteAllText("$bundle/runtime.json",($meta|ConvertTo-Json -Compress))
$digest=(Read-BeRuntimeLock $bundle $editor).digest
$pointer=Join-Path $root "$digest.current"
$env:PATH='';$env:WANG_HOME=$null;$env:WANG_EXE=$null;$env:CC=$null
$env:NO_PROXY='127.0.0.1';$env:no_proxy='127.0.0.1'
$old=& $entry -Root $root -Bundle $oldBundle -Mirror $mirror -Offline |ConvertFrom-Json
$params=@{Root=$root;Bundle=$bundle;Jobs=2}
function Assert-PreviousOnly([string]$Keep='') {
    $before=& $entry -Action Verify -Root $root -Bundle $oldBundle -Offline |ConvertFrom-Json
    if ($before.runtime -cne $old.runtime) {throw 'Previous installation changed'}
    foreach ($item in Get-ChildItem -Force -LiteralPath $root) {
        if ($item.FullName -cne $Keep -and ($item.Name -like 'incoming-*' -or $item.Name -like "$digest.current.*" -or $item.Name -like "be-runtime-$digest-*")) {
            throw "Unpublished runtime left behind: $($item.Name)"
        }
    }
}
function Test-UnwritablePointer([string]$Keep='') {
    # Force the final pointer replacement to fail after both assets validate.
    $null=[IO.Directory]::CreateDirectory($pointer)
    try {
        $failure=''
        try {$null=& $entry @params -Mirror $mirror -Offline} catch {$failure=$_.Exception.Message}
        if (!$failure -or ![IO.Directory]::Exists($pointer)) {throw 'Expected pointer publication refusal'}
        Assert-PreviousOnly $Keep
    } finally {[IO.Directory]::Delete($pointer)}
}
Test-UnwritablePointer
$endpoint="https://$Loopback/mirror/"
$failure=''
try {$null=& $entry @params -Mirror $endpoint -Offline} catch {$failure=$_.Exception.Message}
if (!$failure.Contains("Asset unavailable offline: $archive") -or !$failure.Contains("Asset unavailable offline: $exe")) {
    throw 'Expected both HTTPS requests to be refused before transport'
}
Assert-PreviousOnly
$failure=''
try {$null=& $entry @params -Mirror $endpoint} catch {$failure=$_.Exception.Message}
if (!$failure.Contains("Cannot acquire $archive from mirror") -or !$failure.Contains("Cannot acquire $exe from mirror") -or
    $failure.IndexOf($archive) -gt $failure.IndexOf($exe)) {throw "Expected two ordered mirror failures. $failure"}
Assert-PreviousOnly
$retried=& $entry @params -Mirror $mirror -Offline |ConvertFrom-Json
$cached=& $entry @params -Mirror $endpoint |ConvertFrom-Json
$before=& $entry -Action Verify -Root $root -Bundle $oldBundle -Offline |ConvertFrom-Json
if ($retried.cacheHit -or ($retried.assets.file -join ',') -cne "$archive,$exe" -or
    !$cached.cacheHit -or $cached.assets.Count -or $cached.runtime -cne $retried.runtime -or $before.runtime -cne $old.runtime) {
    throw 'Unexpected retry, cache reuse or previous installation'
}
# An existing publisher owns this exact digest. A competing Prepare must
# neither replace its selection nor remove any generation, even on failure.
$selected=[IO.File]::ReadAllText($pointer)
$lease=[IO.File]::Open("$root/$digest.lock",'Open','ReadWrite','None')
try {
    $busy=$false
    try {$null=& $entry @params -Mirror $mirror -Offline}
    catch [IO.IOException] {$busy=$true}
    if (!$busy -or [IO.File]::ReadAllText($pointer) -cne $selected) {throw 'Digest lease did not exclude a second writer'}
} finally {$lease.Dispose()}
# Keep the previous directory of the *same* digest, so cleanup cannot pass
# by broadly deleting every generation with a matching hash prefix.
[IO.File]::Move($pointer,"$base/selection")
try {Test-UnwritablePointer $cached.runtime}
finally {[IO.File]::Move("$base/selection",$pointer)}
$restored=& $entry @params -Action Verify -Offline |ConvertFrom-Json
if ($restored.runtime -cne $cached.runtime -or [IO.File]::ReadAllText($pointer) -cne $selected) {throw 'Same-digest generation changed'}
[ordered]@{ok=$true;target=$target;emptyPath=$true;cleanup=$true;previousVerified=$true;localRetry=2;cachedTransfers=0;leaseConflict=$true;sameDigestPreserved=$true}|ConvertTo-Json -Compress
