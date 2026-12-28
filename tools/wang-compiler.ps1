#requires -Version 7.7
# Standalone compiler cache. Never invoke a downloaded compiler to verify it.
[CmdletBinding()]
param([ValidateSet('Status','Download','Verify')][string]$Action='Status',
      [string]$Root,[string]$Mirror=$env:BLACKENGINE_MIRROR,[switch]$Offline)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/../scripts/guard.ps1"
. "$PSScriptRoot/bootstrap/runtime.ps1"
. "$PSScriptRoot/bootstrap/apps.ps1"
$target=Get-BeBootstrapTarget
$record=Get-Content -LiteralPath "$PSScriptRoot/../editor/wang-release.json" -Raw | ConvertFrom-Json -AsHashtable
$pin=$record.assets[$target]
if (!$pin -or $record.schema -cne 'be.editor-wang-release/1' -or $record.version -cnotmatch '\A\d+\.\d+\.\d+\z' -or
    $record.tag -cne "v$($record.version)" -or $pin.archive -cnotmatch '\Awang-[0-9a-zA-Z.-]+(?:_[0-9a-zA-Z.-]+)*\.(tar\.gz|msi)\z' -or
    $pin.compilerSha256 -cnotmatch '\A[0-9a-f]{64}\z' -or $pin.archiveSha256 -cnotmatch '\A[0-9a-f]{64}\z') {
    throw "Invalid Wang release for $target"
}
if (!$Root) {
    $Root=if (Get-BeInstalledBundle) {Get-BeInstalledData} else {[IO.Path]::GetFullPath("$PSScriptRoot/../../wang/target/be-toolchains")}
}
$exe=Get-BeExecutableName wang
$folder=Join-Path $Root "compilers/$target/$($pin.compilerSha256)"
Assert-BeRuntimePath $folder
$binary=Join-Path $folder $exe
$payload=[ordered]@{$exe=$pin.compilerSha256}
if ($pin.Contains('hostSha256')) {
    $lib=if ($IsWindows) {'wang_host.dll'} else {'libwang_host.dylib'}
    $payload[$lib]=$pin.hostSha256
}
function Confirm-Compiler([string]$Directory) {
    foreach ($name in $payload.Keys) {
        $file=Join-Path $Directory $name
        Assert-BeRuntimePath $file
        if (![IO.File]::Exists($file) -or (Get-BeRuntimeHash $file) -cne $payload[$name]) {throw "Wang release file hash mismatch: $file"}
    }
    Assert-BeNativeTarget "$Directory/$exe"
    if (!$IsWindows -and !([IO.File]::GetUnixFileMode("$Directory/$exe") -band [IO.UnixFileMode]::UserExecute)) {throw 'Compiler is not executable'}
}
function Expand-Compiler([string]$Archive,[string]$Directory) {
    if ((Get-BeRuntimeHash $Archive) -cne $pin.archiveSha256) {throw 'Wang release archive hash mismatch'}
    if ($IsWindows) {
        $msi="$work/extracted"
        $proc=Start-Process -FilePath "$env:SystemRoot/System32/msiexec.exe" -ArgumentList @('/a',"`"$Archive`"",'/qn',"TARGETDIR=`"$msi`"") -WindowStyle Hidden -PassThru -Wait
        if ($proc.ExitCode) {throw "Wang MSI administrative extraction failed: $($proc.ExitCode)"}
        foreach ($name in $payload.Keys) {
            $files=@(Get-ChildItem -LiteralPath $msi -Recurse -File -Filter $name)
            if ($files.Count -ne 1) {throw "Expected one $name in the Wang release"}
            [IO.File]::Copy($files[0].FullName,"$Directory/$name")
        }
    } else {
        $inputStream=[IO.File]::OpenRead($Archive)
        $gzip=[IO.Compression.GZipStream]::new($inputStream,[IO.Compression.CompressionMode]::Decompress)
        $reader=[System.Formats.Tar.TarReader]::new($gzip)
        try {
            while ($entry=$reader.GetNextEntry()) {
                $name=[IO.Path]::GetFileName($entry.Name)
                if ($name -cnotin $payload.Keys) {continue}
                if ($entry.EntryType -notin 'RegularFile','V7RegularFile' -or $entry.Length -gt 256MB) {throw "Invalid Wang archive entry: $name"}
                $to=[IO.File]::Open("$Directory/$name",'CreateNew','Write','None')
                try {$entry.DataStream.CopyTo($to)} finally {$to.Dispose()}
            }
        } finally { $reader.Dispose(); $gzip.Dispose(); $inputStream.Dispose() }
    }
}
$cached=[IO.Directory]::Exists($folder)
$source='cache'
if ($cached) {Confirm-Compiler $folder}
elseif ($Action -eq 'Verify') {throw 'Wang is not installed. Run be wang download.'}
elseif ($Action -eq 'Download') {
    $local=$Mirror -and [IO.Path]::IsPathFullyQualified($Mirror)
    if (($Offline -or $env:BLACKENGINE_OFFLINE -eq '1') -and !$local) {throw 'Wang unavailable offline. Run be wang download or supply --mirror DIRECTORY.'}
    $parent=[IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($folder)).FullName
    $work=[IO.Directory]::CreateDirectory("$parent/.incoming-$([guid]::NewGuid().ToString('N'))").FullName
    try {
        $stage=[IO.Directory]::CreateDirectory("$work/bin").FullName
        $archive="$work/$($pin.archive)"
        $source=if ($Mirror) {'mirror'} else {'github'}
        if ($local) {
            Assert-BeRuntimePath $Mirror
            if ([IO.File]::Exists("$Mirror/$($pin.archive)")) {
                [IO.File]::Copy("$Mirror/$($pin.archive)",$archive)
            } else {
                foreach ($name in $payload.Keys) {
                    Assert-BeRuntimePath "$Mirror/$name"
                    [IO.File]::Copy("$Mirror/$name","$stage/$name")
                }
            }
        } else {
            $base=if (!$Mirror) {[uri]"https://github.com/neko233-com/wang-mig/releases/download/$($record.tag)/"} else {[uri]($Mirror.TrimEnd('/')+'/')}
            if (!$base.IsAbsoluteUri -or $base.Scheme -ne 'https' -or !$base.Host -or $base.UserInfo -or $base.Query -or $base.Fragment) {throw 'Expected an HTTPS or local mirror'}
            Save-BeRuntimeAsset $base @{file=$pin.archive;bytes=0} $archive (!$Mirror)
        }
        if ([IO.File]::Exists($archive)) { Expand-Compiler $archive $stage }
        if (!$IsWindows) { [IO.File]::SetUnixFileMode("$stage/$exe",[IO.UnixFileMode]'UserRead,UserWrite,UserExecute') }
        Confirm-Compiler $stage
        try { [IO.Directory]::Move($stage,$folder) }
        catch { if (![IO.Directory]::Exists($folder)) {throw}; Confirm-Compiler $folder }
    } finally { [IO.Directory]::Delete($work,$true) }
} else { $source='missing' }
[ordered]@{ok=$true;installed=($source -ne 'missing');version=$record.version;target=$target;source=$source;
    cacheHit=$cached;wangExe=$binary;sha256=$pin.compilerSha256} | ConvertTo-Json -Compress
