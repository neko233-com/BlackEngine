# Reparse-point negative tests use only newly created ignored fixtures.
# The fixture is intentionally retained; no existing file is removed.
#requires -Version 7.5
param([Parameter(Mandatory)][string]$WorkspaceRoot,[Parameter(Mandatory)][string]$WideLab,[Parameter(Mandatory)][string]$TemplateRun)
$ErrorActionPreference='Stop'; $PSNativeCommandUseErrorActionPreference=$false
. "$PSScriptRoot/paths.ps1"
$engine=(Get-BeStaticPlainPath (Join-Path $PSScriptRoot '../..')).FullName
$workspace=(Get-BeStaticPlainPath $WorkspaceRoot).FullName
$wide=(Get-BeStaticPlainPath $WideLab).FullName
$template=(Get-BeStaticPlainPath $TemplateRun).FullName
$root=(Get-BeStaticPlainPath (Join-Path $engine 'build/static-two-gpu')).FullName
$fixture=Join-Path $root ('path-test-'+[guid]::NewGuid().ToString('N'))
if([IO.Path]::Exists($fixture)){throw 'Fixture exists'}
[IO.Directory]::CreateDirectory($fixture) | Out-Null
[IO.File]::WriteAllText("$fixture/.owned",'static-two-path-test/1')
$pwsh=(Get-Process -Id $PID).Path
function Reject([string]$Script,[string[]]$Arguments) {
    $output=@(& $pwsh -NoProfile -File $Script @Arguments 2>&1 | Out-String) -join ''
    if($LASTEXITCODE -eq 0 -or $output -notmatch 'Linked path:' -or $output -match 'BTS_PROBE_OK|RUN_DIRECTORY=') {
        throw "Linked input was not rejected before execution: $output"
    }
}
$args=@('-WorkspaceRoot',$workspace,'-WideLab',$wide,'-TemplateRun',$template)

# A normal input file underneath a linked control directory must be rejected.
$fakeWide=Join-Path $fixture 'fake-wide'; [IO.Directory]::CreateDirectory($fakeWide) | Out-Null
[IO.File]::Copy("$wide/player.cpp","$fakeWide/player.cpp",$false)
$null=New-Item -ItemType Junction -Path "$fakeWide/control" -Target "$wide/control"
Reject "$PSScriptRoot/build.ps1" @('-WorkspaceRoot',$workspace,'-WideLab',$fakeWide,'-TemplateRun',$template)
'PASS linked intermediate input directory rejected'

# A file symlink is also rejected rather than followed.
$fakeFile=Join-Path $fixture 'fake-file'; [IO.Directory]::CreateDirectory($fakeFile) | Out-Null
$linkMade=$false
try { $null=New-Item -ItemType SymbolicLink -Path "$fakeFile/player.cpp" -Target "$wide/player.cpp" -ErrorAction Stop; $linkMade=$true }
catch { "SKIP file symbolic-link creation unavailable: $($_.Exception.Message)" }
if($linkMade){
    Reject "$PSScriptRoot/build.ps1" @('-WorkspaceRoot',$workspace,'-WideLab',$fakeFile,'-TemplateRun',$template)
    'PASS linked input file rejected'
}

# The output build directory itself must be checked before creating a child.
$fakeEngine=Join-Path $fixture 'fake-engine'; $fakeTests=Join-Path $fakeEngine 'tests/windows-static-two'
[IO.Directory]::CreateDirectory($fakeTests) | Out-Null
foreach($name in 'build.ps1','paths.ps1','test.ps1','test-wire.ps1','test-inputs.ps1') {
    [IO.File]::Copy((Join-Path $PSScriptRoot $name),(Join-Path $fakeTests $name),$false)
}
$target=Join-Path $fixture 'linked-build-target'; [IO.Directory]::CreateDirectory($target) | Out-Null
$null=New-Item -ItemType Junction -Path "$fakeEngine/build" -Target $target
Reject "$fakeTests/build.ps1" $args
if(@(Get-ChildItem -LiteralPath $target -Force).Count -ne 0){throw 'Output was created through a linked build directory'}
'PASS linked build rejected before output creation'

# An ordinary run under that linked build must fail before test output starts.
$fakeRun=Join-Path $target ('static-two-gpu/run-'+[guid]::NewGuid().ToString('N'))
[IO.Directory]::CreateDirectory($fakeRun) | Out-Null
[IO.File]::WriteAllText("$fakeRun/.owned",'static-two-layer-gpu/1')
$linkedRun=Join-Path $fakeEngine ('build/static-two-gpu/'+[IO.Path]::GetFileName($fakeRun))
foreach($name in 'test.ps1','test-wire.ps1','test-inputs.ps1') {
    Reject (Join-Path $fakeTests $name) @('-RunDirectory',$linkedRun)
}
if(@(Get-ChildItem -LiteralPath $fakeRun -Directory -Force).Count -ne 0){throw 'Test output was created through a linked build directory'}
'PASS all test entry points reject linked run ancestry before output creation'

# The optional real-texture input must also reject a linked parent directory.
$realDir=Join-Path $fixture 'texture-target'; [IO.Directory]::CreateDirectory($realDir) | Out-Null
[IO.File]::WriteAllBytes("$realDir/a.btx",[byte[]]@(66,84,88,49,1,0,0,0,1,0,0,0,0,0,0,255))
$digest=(Get-FileHash "$realDir/a.btx").Hash
$linkDir=Join-Path $fixture 'texture-link'; $null=New-Item -ItemType Junction -Path $linkDir -Target $realDir
Reject "$PSScriptRoot/build.ps1" ($args+@('-Texture0',"$linkDir/a.btx",'-Texture1',"$realDir/a.btx",'-Texture0Sha256',$digest,'-Texture1Sha256',$digest))
'PASS optional texture under linked ancestry rejected'
"PATH_FIXTURE=$fixture"
