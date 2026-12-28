#requires -Version 7.7
# Installed players use the same release ABI as their WBC compiler. No source
# checkout, Rust build or installer scripts from a module are needed.
param([Parameter(Mandatory)][ValidateSet('android','ios')][string]$Target,
      [ValidateSet('Status','Install','Require')][string]$Action='Status',
      [string]$Mirror=$env:BLACKENGINE_PLATFORM_MIRROR)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/wang.ps1"
. "$PSScriptRoot/bootstrap/runtime.ps1"
$engine=Split-Path $PSScriptRoot
$pin=Get-BeSdkLock
$lock=Get-Content "$engine/platforms/runtime.lock.json" -Raw | ConvertFrom-Json -AsHashtable
if ($lock.format -cne 'be.platform-runtime/1' -or $lock.version -cne $pin.version -or $lock.commit -cne $pin.commit -or
    $lock.abi -ne 2 -or $lock.headerSha256 -cne $pin.headerSha256 -or (Get-BeRuntimeHash "$engine/tools/ios/WangEmbed.h") -cne $lock.headerSha256) {
    throw 'Incompatible Wang platform runtime lock'
}
$module=$lock.modules[$Target]
if ($module.file -cne "blackengine-$Target-wang-$($pin.version).zip" -or $module.entries.Count -ne 2 -or
    $module.sha256 -cnotmatch '\A[a-f0-9]{64}\z' -or $module.bytes -gt 256MB) {throw 'Invalid platform module'}
$homeDir=Get-BeInstalledData
$location=Join-Path $homeDir "platforms/$Target/$($module.sha256)"
Assert-BeRuntimePath $location
function Test-PlatformFiles([string]$Dir) {
    foreach ($key in $module.entries.Keys) {
        if ($key -cnotmatch '\A(?:(?:x86_64|arm64-v8a)/libwang_embed\.so|aarch64-apple-ios(?:-sim)?/libwang_embed\.a)\z') {throw 'Unexpected runtime file'}
        $path=Join-Path $Dir $key
        Assert-BeRuntimePath $path
        if (![IO.File]::Exists($path) -or [IO.FileInfo]::new($path).Length -ne $module.entries[$key].bytes -or
            (Get-BeRuntimeHash $path) -cne $module.entries[$key].sha256) {return $false}
    }
    return $true
}
$bundled="$engine/sdk/mobile"
$installed=Test-PlatformFiles $location
$source=if ($installed) {'cache'} else {'missing'}
if (!$installed -and $Action -eq 'Install') {
    if ([IO.Path]::Exists($location)) {throw "Damaged platform cache. Move it aside and retry: $location"}
    $dir=[IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($location)).FullName
    $work=[IO.Directory]::CreateDirectory("$dir/.download-$([guid]::NewGuid().ToString('N'))").FullName
    try {
        $archive="$work/module.zip"
        $search=if ($Mirror) {@($Mirror)} else {
            @($bundled,(Split-Path $engine),"$HOME/Downloads","$engine/dist/modules-$($pin.version)")
        }
        $local=$null
        foreach ($folder in $search) {
            if (![IO.Path]::IsPathFullyQualified($folder)) {continue}
            $candidate=Join-Path $folder $module.file
            if ([IO.File]::Exists($candidate)) { $local=$candidate;break }
        }
        if ($local) {
            Assert-BeRuntimeAsset $local $module
            [IO.File]::Copy($local,$archive)
            $source='local'
        } else {
            if ($env:BLACKENGINE_OFFLINE -eq '1' -or ($Mirror -and [IO.Path]::IsPathFullyQualified($Mirror))) {
                throw "Supply $($module.file) in the local module directory"
            }
            $version=(Get-Content "$engine/wang.toml" -Raw) -replace '(?s).*?version\s*=\s*"([0-9.]+)".*','$1'
            $base=if ($Mirror) {[uri]($Mirror.TrimEnd('/')+'/')} else {[uri]"https://github.com/neko233-com/BlackEngine/releases/download/v$version/"}
            if (!$base.IsAbsoluteUri -or $base.Scheme -ne 'https' -or $base.UserInfo -or $base.Query -or $base.Fragment) {throw 'Expected an HTTPS module mirror'}
            try { Save-BeRuntimeAsset $base $module $archive (!$Mirror) }
            catch {throw "Cannot download $($module.file). Place the verified ZIP beside the engine or use --mirror DIRECTORY. $($_.Exception.Message)"}
            $source='https'
        }
        Assert-BeRuntimeAsset $archive $module
        $zip=[IO.Compression.ZipFile]::OpenRead($archive)
        try {
            if ($zip.Entries.Count -ne $module.entries.Count) {throw 'Unexpected platform archive contents'}
            foreach ($key in $module.entries.Keys) {
                $item=$zip.GetEntry($key)
                if (!$item -or $item.Length -ne $module.entries[$key].bytes -or $item.Length -gt 256MB) {throw 'Invalid platform member'}
                $path=Join-Path "$work/ready" $key
                [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($path))
                [IO.Compression.ZipFileExtensions]::ExtractToFile($item,$path,$false)
            }
        } finally {$zip.Dispose()}
        if (!(Test-PlatformFiles "$work/ready")) {throw 'Platform runtime verification failed'}
        try { [IO.Directory]::Move("$work/ready",$location) }
        catch {if (!(Test-PlatformFiles $location)) {throw}}
        $installed=$true
    } finally { [IO.Directory]::Delete($work,$true) }
}
if (!$installed -and $Action -eq 'Require') {throw "Run be platform install $Target before building"}
[pscustomobject]@{target=$Target;installed=$installed;source=$source;root=$location;file=$module.file;bytes=$module.bytes
    version=$lock.version;tag=$pin.tag;commit=$lock.commit;entries=$module.entries;abi=$lock.abi;headerSha256=$lock.headerSha256}
