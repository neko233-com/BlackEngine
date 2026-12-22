#requires -Version 7.7
[CmdletBinding()]
param([string]$Wang)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../scripts/guard.ps1"
. "$PSScriptRoot/resolve-gui.ps1"
if (!$Wang) { $Wang=Get-Wang }
$entry="$PSScriptRoot/bootstrap.ps1"
function Assert-BootstrapRejected([scriptblock]$Action,[string]$Reason) {
    try { $null=& $Action } catch { if ($_.Exception.Message -match $Reason) { return }; throw }
    throw "Expected rejection: $Reason"
}
$run=New-BeRunCache
$before=@($env:PATH,$env:WANG_EXE,$env:WANG_HOME,$env:CC)
$cc=if ($env:CC) { $env:CC } else { 'cc' }
$linker=Get-Command $cc -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
try {
    $base=$run.FullName
    $bundle=Join-Path $base 'read only 安装'
    $root=Join-Path $base 'user data'
    $mirror=[IO.Directory]::CreateDirectory("$base/mirror").FullName
    $stage=& $entry -Action Stage -Root $bundle -Wang $Wang | ConvertFrom-Json
    if (!$stage.ok -or $stage.bundled -cne $bundle) { throw 'Failed release staging' }
    Assert-BootstrapRejected { & $entry -Action Stage -Root $bundle -Wang $Wang } 'fresh'
    $manifest=[IO.File]::ReadAllText($stage.manifest)
    $lock=$manifest | ConvertFrom-Json
    $env:WANG_EXE=$null
    $env:WANG_HOME=$null
    $env:CC=$null
    $env:PATH=$mirror
    $params=@{Root=$root;Bundle=$bundle;Offline=$true}
    foreach ($invalid in 0,5) {
        Assert-BootstrapRejected { & $entry -Action Prepare @params -Jobs $invalid } 'range|validation|between|大于|范围'
    }
    Assert-BootstrapRejected { & $entry -Action Verify @params } 'unavailable'
    if (Test-Path -LiteralPath $root) { throw 'Verify created the data directory' }
    Assert-BootstrapRejected { & $entry -Action Prepare @params -Mirror 'http://example.invalid' } 'HTTPS'
    Assert-BootstrapRejected { & $entry -Action Prepare @params -Mirror 'https://user@example.invalid' } 'HTTPS'
    [IO.File]::WriteAllText($stage.manifest,$manifest.Replace($lock.wang.file,'../wrong'))
    Assert-BootstrapRejected { & $entry -Action Prepare @params } 'asset'
    $wrongArray=$manifest.Replace('"'+$lock.wang.file+'"','["'+$lock.wang.file+'"]')
    [IO.File]::WriteAllText($stage.manifest,$wrongArray)
    Assert-BootstrapRejected { & $entry -Action Verify @params } 'asset'
    [IO.File]::WriteAllText($stage.manifest,$manifest.Replace('"target":','"target":"other","target":'))
    Assert-BootstrapRejected { & $entry -Action Prepare @params } 'duplicate|already'
    [IO.File]::WriteAllText($stage.manifest,$manifest.Replace([string]$lock.wang.bytes,'999999999'))
    Assert-BootstrapRejected { & $entry -Action Prepare @params } 'asset'
    [IO.File]::WriteAllText($stage.manifest,$manifest.Replace($lock.gui.commit,('0'*40)))
    Assert-BootstrapRejected { & $entry -Action Prepare @params } 'pin'
    [IO.File]::WriteAllText($stage.manifest,$manifest.Replace($lock.target,'wrong-target'))
    Assert-BootstrapRejected { & $entry -Action Prepare @params } 'target'
    [IO.File]::WriteAllText($stage.manifest,$manifest)
    $zip=$lock.gui.file
    [IO.File]::Move("$bundle/$zip","$base/$zip")
    Assert-BootstrapRejected { & $entry -Action Prepare @params } 'offline'
    Assert-BootstrapRejected { & $entry -Action Prepare @params -Mirror 'https://example.invalid/mirror' } 'offline'
    if (!$IsWindows) {
        $null=[IO.File]::CreateSymbolicLink("$mirror/$zip","$base/$zip")
        try { Assert-BootstrapRejected { & $entry -Action Prepare @params -Mirror $mirror } 'Linked' }
        finally { [IO.File]::Delete("$mirror/$zip") }
    }
    [IO.File]::Copy("$base/$zip","$mirror/$zip")
    $stream=[IO.File]::OpenWrite("$mirror/$zip")
    try { $stream.WriteByte(0) } finally { $stream.Dispose() }
    Assert-BootstrapRejected { & $entry -Action Prepare @params -Mirror $mirror } 'hash'
    Assert-BootstrapRejected { & $entry -Action Verify @params } 'unavailable'
    [IO.File]::Copy("$base/$zip","$mirror/$zip",$true)
    [IO.File]::WriteAllText("$bundle/$zip",'damaged local payload')
    Assert-BootstrapRejected { & $entry -Action Prepare @params } 'length'
    $compiler=$lock.wang.file
    [IO.File]::Move("$bundle/$compiler","$mirror/$compiler")
    $ready=& $entry -Action Prepare @params -Mirror $mirror -Jobs 4 | ConvertFrom-Json
    if (!$ready.ok -or $ready.cacheHit -or $ready.source -ne 'mirror' -or $ready.root -cne $root) { throw 'Mirror retry failed' }
    if (($ready.assets.file -join ',') -cne "$zip,$compiler" -or ($ready.assets.source -join ',') -cne 'mirror,mirror') {
        throw 'Unexpected mirror order or origin'
    }
    if ((Get-FileHash -LiteralPath $ready.wangExe).Hash -ne (Get-FileHash -LiteralPath $Wang).Hash) { throw 'Compiler changed' }
    if (!(Test-Path -LiteralPath "$($ready.guiRoot)/src/gui.wang") -or
        (Test-Path -LiteralPath "$($ready.guiRoot)/fonts/make-private.ps1")) { throw 'Unexpected GUI payload' }
    if ([IO.File]::ReadAllText("$bundle/$zip") -cne 'damaged local payload') { throw 'Bootstrap modified installer bytes' }
    [IO.File]::Move("$mirror/$zip","$bundle/$zip",$true)
    [IO.File]::Move("$mirror/$compiler","$base/$compiler")
    $again=& $entry -Action Prepare @params -Mirror $mirror | ConvertFrom-Json
    if (!$again.cacheHit -or $again.runtime -cne $ready.runtime -or $again.assets.Count) { throw 'Verified offline cache not reused' }
    [IO.File]::WriteAllText("$($ready.guiRoot)/src/gui.wang",'broken')
    Assert-BootstrapRejected { & $entry -Action Verify @params } 'tree'
    Assert-BootstrapRejected { & $entry -Action Prepare @params } 'offline'
    $pointer=Get-Item -Path "$root/*.current"
    $previous=[IO.File]::ReadAllText($pointer.FullName)
    [IO.File]::Move("$bundle/$zip","$base/missing.zip")
    Assert-BootstrapRejected { & $entry -Action Prepare @params -Mirror $mirror -Jobs 2 } ([Regex]::Escape($zip)+'.*'+[Regex]::Escape($compiler))
    if ([IO.File]::ReadAllText($pointer.FullName) -cne $previous -or @(Get-ChildItem -LiteralPath $root -Filter 'incoming-*').Count) {
        throw 'Failed fetch changed the active generation or leaked its stage'
    }
    [IO.File]::Move("$base/missing.zip","$bundle/$zip")
    [IO.File]::Move("$base/$($lock.wang.file)","$bundle/$($lock.wang.file)")
    $fixed=& $entry -Action Prepare @params -Jobs 1 | ConvertFrom-Json
    if (($fixed.assets.source -join ',') -cne 'bundled,bundled') { throw 'Serial repair order changed' }
    if ($fixed.source -ne 'bundled' -or $fixed.runtime -eq $ready.runtime -or
        [IO.File]::ReadAllText("$($ready.guiRoot)/src/gui.wang") -ne 'broken') { throw 'Damaged generation was overwritten' }
    $checked=& $entry -Action Verify @params | ConvertFrom-Json
    if (!$checked.cacheHit -or $checked.runtime -cne $fixed.runtime) { throw 'Repaired generation not activated' }
    . "$PSScriptRoot/bootstrap/runtime.ps1"
    $actual=Get-BeBundledGuiRoot -Editor "$PSScriptRoot/../editor" -WangHome $fixed.wangHome -Bundle $bundle
    if ($actual -cne $fixed.guiRoot -or (Get-BeBundledGuiRoot -WangHome $base -Bundle $bundle)) { throw 'Bundled/source routing mismatch' }
    $env:WANG_HOME=$fixed.wangHome
    $app=[IO.Directory]::CreateDirectory("$base/app").FullName
    $relative=[IO.Path]::GetRelativePath($app,$fixed.guiRoot).Replace('\','/')
    [IO.File]::WriteAllText("$app/wang.toml",@"
[package]
name = "bootstrap-probe"
version = "0.1.0"
entry = "Ready.test.wang"
[dependencies]
gui = { path = "$relative" }
"@)
    [IO.File]::Copy("$PSScriptRoot/bootstrap/Ready.test.wang","$app/Ready.test.wang")
    Push-Location $app
    try {
        Invoke-BeProcess $fixed.wangExe @('check','Ready.test.wang','--ownership') 60 -SlotWaitSeconds 30 | Out-Host
        $suite=@('test','Ready.test.wang','--strict','--quiet','-j','1')
        Invoke-BeProcess $fixed.wangExe $suite 60 -SlotWaitSeconds 30 | Out-Host
        # Native linking is a separate SDK prerequisite, never installed by Prepare.
        if ($linker) { $env:CC=$linker.Source }
        Invoke-BeProcess $fixed.wangExe ($suite+'--native') 60 -SlotWaitSeconds 30 | Out-Host
    } finally { Pop-Location }
    [IO.File]::WriteAllText($fixed.wangExe,'broken')
    Assert-BootstrapRejected { & $entry -Action Verify @params } 'compiler|length'
    [ordered]@{ok=$true;target=$stage.target;offline=$true;git=$false;mirror='local';repair=$true;import='gui';hostLinker=$env:CC} | ConvertTo-Json -Compress
} finally {
    $env:PATH,$env:WANG_EXE,$env:WANG_HOME,$env:CC=$before
    Close-BeRunCache $run
}
