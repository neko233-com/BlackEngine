#requires -Version 7.7
# Verifies POSIX application state outside the Wang script sandbox.
param([switch]$Https)
$ErrorActionPreference='Stop'
if(!$IsLinux -and !$IsMacOS){throw 'Requires a supported POSIX Player host'}
$arch=[Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture
if(($IsLinux -and $arch -ne 'X64') -or ($IsMacOS -and $arch -ne 'Arm64')){
    throw 'Requires the native Linux x64 or Apple Silicon arm64 Player host'
}
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
. "$root/scripts/guard.ps1"
$bounded=New-BeRunCache
$external=[IO.Directory]::CreateTempSubdirectory('be-player-feed-')
try{
    $directory=$external.FullName
    if($IsMacOS -and $directory.StartsWith('/var/',[StringComparison]::Ordinal)){$directory='/private'+$directory}
    $source=Join-Path $directory 'source'
    [IO.File]::WriteAllText($source,'unchanged')
    [void][IO.File]::CreateSymbolicLink((Join-Path $directory 'foreign'),$source)
    $mkfifo=(Get-Command mkfifo -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
    & $mkfifo (Join-Path $directory 'pipe')
    if($LASTEXITCODE){throw 'Cannot create a private FIFO fixture'}
    $test=Join-Path $PSScriptRoot 'tests/PlayerFeedHttpProbe.wang'
    $binary=Invoke-BeBuildBin -Wang (Get-Wang) -Root $root -Entry $test -OutDir "$($bounded.FullName)/bin" `
        -RequireOwnership -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 160 -SlotWaitSeconds 25
    $arguments=@($directory)
    if($Https){$arguments+='--https'}
    Push-Location -LiteralPath $bounded.FullName
    try{$result=Invoke-BeProcess $binary.Exe.FullName $arguments 65 -SlotWaitSeconds 25}
    finally{Pop-Location}
    if(($result -join "`n") -notmatch 'native-player-feed-private-receipt-ok'){throw 'Missing native feed proof'}
    $state=Join-Path $directory 'State/Presentation'
    $private=[IO.UnixFileMode]'UserRead, UserWrite, UserExecute'
    $fileMode=[IO.UnixFileMode]'UserRead, UserWrite'
    if([IO.File]::GetUnixFileMode($state) -ne $private -or
        [IO.File]::GetUnixFileMode((Join-Path $state 'accepted.json')) -ne $fileMode -or
        [IO.File]::GetUnixFileMode((Join-Path $state 'channel.lock')) -ne $fileMode){throw 'Unexpected Player update permissions'}
    [ordered]@{ok=$true;host=[string]$arch;https=[bool]$Https;lock=$true;receipt=$true;rejected='symlink, FIFO, unbounded read'} |
        ConvertTo-Json -Compress
}finally{
    $external.Delete($true)
    Close-BeRunCache $bounded
}
