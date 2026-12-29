#requires -Version 7.7
# Maintainer entry. Only Android and iOS are BlackEngine-produced ZIPs.
# Windows and Web are byte-for-byte SDKs from the pinned Wang release.
# Supply -SdkDirectory for local archives, or omit it to use Wang Releases.
# -RebuildMobile invokes both release builders. Otherwise require their receipts.
# -SdkOnly and -WebOnly retain mobile records only within the same release.
# A run without -UpdateLock verifies the reviewed lock before exposing outputs.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Out,
    [string]$SdkDirectory,
    [switch]$UpdateLock,
    [switch]$WebOnly,
    [switch]$SdkOnly,
    [switch]$RebuildMobile
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/wang.ps1"
. "$PSScriptRoot/../editor/tools/resolve-compiler.ps1"
. "$PSScriptRoot/../web/embed-sdk.ps1"

function Get-BePlatformArtifact([string]$Path) {
    Assert-BeRuntimePath $Path
    $item=Get-Item -LiteralPath $Path -Force
    if ($item -isnot [IO.FileInfo] -or $item.Length -lt 1 -or $item.Length -gt 256MB) {
        throw "Invalid runtime artifact: $Path"
    }
    [ordered]@{bytes=$item.Length;sha256=Get-BeRuntimeHash $item.FullName}
}

function Get-BeGameplayRuntime([string]$Compiler,[string]$Work) {
    # Wang can override its embedded VM from the environment or a sidecar.
    # Only its own embedded runtime can enter a new release lock.
    if ($env:WANG_WASM_RUNTIME -or [IO.Path]::Exists((Join-Path (Split-Path $Compiler) 'wang_wasm.wasm'))) {
        throw 'Remove the Web VM override and use the standalone published Wang compiler.'
    }
    [IO.File]::WriteAllLines("$Work/wang.toml",@('[package]','name="web-runtime"','version="0.1.0"','entry="Entry.wang"'))
    [IO.File]::WriteAllText("$Work/Entry.wang","fn main(){}"+[char]10)
    Push-Location -LiteralPath $Work
    try { $null=Invoke-BeProcess $Compiler @('build','Entry.wang','--target','wasm','-o','bundle') 120 -SlotWaitSeconds 30 }
    finally { Pop-Location }
    $file="$Work/bundle/wang_wasm.wasm"
    $hash=Read-BeWebRuntimeHash $file 16MB
    [ordered]@{bytes=([IO.FileInfo]$file).Length;sha256=$hash}
}

function Read-BePublishedSdk([string]$Id,[string]$Destination,[string]$Work) {
    $web=$Id -ceq 'web'
    if ($web) {
        $format='wang-web-embed-sdk/1';$target='wasm32-unknown-unknown'
        $names=@('LICENSE','wang_embed.h','wang_embed_web.h','wang_embed.wasm')
    } else {
        $format='wang-embed-sdk/1';$target='x86_64-pc-windows-msvc'
        $names=@('LICENSE','wang_embed.dll','wang_embed.dll.lib','wang_embed.h')
    }
    $name="$($format.Split('/')[0])-$($release.version)-$target.zip"
    $hash=$release.archives[$name]
    $archive=Join-Path $Destination $name
    if ($SdkDirectory) {
        $inputFile=Join-Path $SdkDirectory $name
        if ((Get-BePlatformArtifact $inputFile).sha256 -cne $hash) {throw "Wrong official archive: $name"}
        [IO.File]::Copy($inputFile,$archive)
    } else {
        if ($env:BLACKENGINE_OFFLINE -eq '1') {throw 'Use -SdkDirectory to supply official release SDKs offline.'}
        $base=[uri]"https://github.com/neko233-com/wang-mig/releases/download/$($release.tag)/"
        Save-BeRuntimeAsset $base @{file=$name;bytes=0} $archive $true
    }
    $asset=Get-BePlatformArtifact $archive
    if ($asset.sha256 -cne $hash) {throw "Wang release digest mismatch: $name"}
    $dir=[IO.Directory]::CreateDirectory((Join-Path $Work $Id)).FullName
    $zip=[IO.Compression.ZipFile]::OpenRead($archive)
    try {
        if ($zip.Entries.Count -ne $names.Count+1) {throw "Unexpected $Id SDK inventory"}
        foreach ($leaf in $names+@('manifest.json')) {
            $entry=$zip.GetEntry($leaf)
            if (!$entry -or $entry.Length -lt 1 -or $entry.Length -gt 256MB -or
                (($entry.ExternalAttributes -shr 16) -band 0xf000) -notin 0,0x8000 -or
                ($leaf -ceq 'manifest.json' -and $entry.Length -gt 65536)) {throw "Invalid SDK entry: $leaf"}
            [IO.Compression.ZipFileExtensions]::ExtractToFile($entry,(Join-Path $dir $leaf),$false)
        }
    } finally { $zip.Dispose() }
    $meta=Get-Content -LiteralPath "$dir/manifest.json" -Raw | ConvertFrom-Json -AsHashtable -DateKind String
    if ($meta.format -cne $format -or $meta.source -cne $release.commit -or $meta.target -cne $target -or
        $meta.version -cne $release.version -or $meta.abi_version -ne $release.abi -or
        ($web -and $meta.scratch_version -ne 1) -or $meta.files.Count -ne $names.Count) {
        throw "Unexpected SDK metadata: $name"
    }
    $entries=[ordered]@{}
    foreach ($leaf in $names) {
        $file=Get-BePlatformArtifact "$dir/$leaf"
        $record=$meta.files[$leaf]
        if ($file.bytes -ne $record.bytes -or $file.sha256 -cne $record.sha256.ToLowerInvariant()) {
            throw "Wrong SDK member: $leaf"
        }
        if ($leaf -cne 'LICENSE') {$entries[$leaf]=$file}
    }
    if ($web) {
        if ($entries['wang_embed.h'].sha256 -cne $release.headerSha256 -or
            $entries['wang_embed_web.h'].sha256 -cne $release.webHeaderSha256 -or
            (Read-BeWebRuntimeHash "$dir/wang_embed.wasm" 16MB) -cne $entries['wang_embed.wasm'].sha256) {
            throw 'Web SDK runtime or header mismatch'
        }
        $entries=[ordered]@{'wang_embed.wasm'=$entries['wang_embed.wasm'];'wang_wasm.wasm'=Get-BeGameplayRuntime $compiler $Work}
    } else {
        # The official Windows ZIP may use CRLF. Compare the normalized C API
        # to the upstream header, and lock the original Windows bytes above.
        $text=[IO.File]::ReadAllText("$dir/wang_embed.h",[Text.UTF8Encoding]::new($false,$true))
        if ((Get-BeSha256Text $text.Replace("`r`n","`n")) -cne $release.headerSha256) {
            throw 'Unexpected Windows Embed ABI header'
        }
    }
    [ordered]@{file=$name;bytes=$asset.bytes;sha256=$hash;entries=$entries}
}

function New-BeMobileModule([string]$Id,$Rows,[string]$Destination) {
    $items=[ordered]@{}
    foreach ($row in $Rows) {
        if ($Id -ceq 'ios') {
            if ($row.triple -ceq 'aarch64-apple-darwin') {continue}
            if ($row.triple -cnotin 'aarch64-apple-ios','aarch64-apple-ios-sim') {throw 'Invalid iOS target'}
            $key="$($row.triple)/libwang_embed.a";$file=$row.library;$bytes=$row.bytes;$hash=$row.sha256
        } else {
            if ($row.abi -cnotin 'arm64-v8a','x86_64' -or !$row.verified -or $row.minimumLoadAlignment -lt 16384) {
                throw 'Invalid Android target or page alignment'
            }
            $key="$($row.abi)/libwang_embed.so";$file=$row.libraryPath;$bytes=$row.libraryBytes;$hash=$row.librarySha256
        }
        if ($bytes -lt 1 -or $bytes -gt 256MB -or $hash -cnotmatch '\A[a-f0-9]{64}\z') {throw "Invalid mobile receipt: $key"}
        $items.Add($key,@{file=$file;bytes=$bytes;sha256=$hash})
    }
    if ($items.Count -ne 2) {throw "Incomplete mobile inventory: $Id"}
    $name="blackengine-$Id-wang-$($release.version).zip"
    $archive=Join-Path $Destination $name
    $zip=[IO.Compression.ZipFile]::Open($archive,'Create')
    $entries=[ordered]@{}
    try {
        foreach ($key in $items.Keys | Sort-Object) {
            $item=$items[$key]
            Assert-BeRuntimeAsset $item.file $item
            $entry=$zip.CreateEntry($key,[IO.Compression.CompressionLevel]::Optimal)
            $entry.LastWriteTime=[DateTimeOffset]::new(2000,1,1,0,0,0,[TimeSpan]::Zero)
            $stream=$entry.Open()
            try {
                $source=[IO.File]::OpenRead($item.file)
                try { $source.CopyTo($stream) } finally { $source.Dispose() }
            } finally { $stream.Dispose() }
            $entries[$key]=[ordered]@{bytes=$item.bytes;sha256=$item.sha256}
        }
    } finally { $zip.Dispose() }
    $zip=[IO.Compression.ZipFile]::OpenRead($archive)
    try {
        foreach ($key in $entries.Keys) {
            $entry=$zip.GetEntry($key);$stream=$entry.Open()
            try { $sha=[Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData($stream)) }
            finally { $stream.Dispose() }
            if ($entry.Length -ne $entries[$key].bytes -or $sha -cne $entries[$key].sha256) {
                throw "Changed mobile input: $key"
            }
        }
    } finally { $zip.Dispose() }
    $asset=Get-BePlatformArtifact $archive
    [ordered]@{file=$name;bytes=$asset.bytes;sha256=$asset.sha256;entries=$entries}
}

if (($WebOnly -and $SdkOnly) -or ($RebuildMobile -and ($WebOnly -or $SdkOnly))) {
    throw 'Select only one of -WebOnly, -SdkOnly or -RebuildMobile.'
}
$Out=[IO.Path]::GetFullPath($Out,$PWD.Path)
Assert-BeRuntimePath $Out
if ([IO.Path]::Exists($Out)) {throw 'Choose a fresh platform output directory'}
if ($SdkDirectory) {$SdkDirectory=[IO.Path]::GetFullPath($SdkDirectory,$PWD.Path)}
$path=[IO.Path]::GetFullPath("$PSScriptRoot/../platforms/runtime.lock.json")
Assert-BeRuntimePath $path
$original=[IO.File]::ReadAllText($path)
$previous=$original | ConvertFrom-Json -AsHashtable -DateKind String
$release=Get-BeSdkLock
$compiler=Resolve-PublishedEditorCompiler
$compilerPin=$release.assets[(Get-BeBootstrapTarget)]
if ($compilerPin.Contains('hostSha256')) {
    $lib=if ($IsWindows) {'wang_host.dll'} else {'libwang_host.dylib'}
    if ((Get-BePlatformArtifact (Join-Path (Split-Path $compiler) $lib)).sha256 -cne $compilerPin.hostSha256) {
        throw 'Wang runtime library hash mismatch'
    }
}
$partial=$WebOnly -or $SdkOnly
if ($partial -and ($previous.format -cne 'be.platform-runtime/1' -or $previous.commit -cne $release.commit -or
    $previous.version -cne $release.version -or $previous.abi -ne $release.abi -or $previous.headerSha256 -cne $release.headerSha256)) {
    throw 'A release change requires a full rebuild of all platform modules.'
}

$stage="$Out.partial-$([guid]::NewGuid().ToString('N'))"
$pending="$path.$([guid]::NewGuid().ToString('N')).tmp"
$run=New-BeRunCache
try {
    $null=[IO.Directory]::CreateDirectory($stage)
    if (!$WebOnly) {$windows=Read-BePublishedSdk 'windows-embed' $stage $run.FullName}
    $webModule=Read-BePublishedSdk 'web' $stage $run.FullName
    if ($partial) {
        $lock=$previous
        if ($SdkOnly) {$lock.modules.Remove('web')}
    } else {
        if ($RebuildMobile) {
            & "$PSScriptRoot/apple/build-embed.ps1" -Action Build | Out-Host
            & "$PSScriptRoot/android/build-embed.ps1" -Action build -Force | Out-Host
        }
        $apple=& "$PSScriptRoot/apple/build-embed.ps1" -Action Status | ConvertFrom-Json
        $android=& "$PSScriptRoot/android/build-embed.ps1" -Action status | ConvertFrom-Json
        if (!$apple.installed -or !$android.verified -or $apple.publisherArchives -or $android.publisherArchives -or
            $apple.tagCommit -cne $release.commit -or $android.wangReleaseCommit -cne $release.commit -or
            $apple.headerSha256 -cne $release.headerSha256 -or $apple.compiler.sha256 -cne $compilerPin.compilerSha256 -or
            $android.wangCompilerSha256 -cne $compilerPin.compilerSha256) {
            throw 'Missing verified Wang release libraries. Prepare both Embed builds or use -RebuildMobile.'
        }
        $lock=[ordered]@{format='be.platform-runtime/1';version=$release.version;commit=$release.commit;abi=$release.abi
            headerSha256=$release.headerSha256}
        if ($previous.Contains('macOS')) {$lock.macOS=$apple.macosRuntime.sha256}
        $lock.modules=[ordered]@{
            android=New-BeMobileModule 'android' $android.libraries $stage
            ios=New-BeMobileModule 'ios' $apple.targets $stage
        }
    }
    if (!$WebOnly) {$lock.modules['windows-embed']=$windows}
    $lock.modules['web']=$webModule
    $members=[ordered]@{
        android=@('arm64-v8a/libwang_embed.so','x86_64/libwang_embed.so')
        ios=@('aarch64-apple-ios/libwang_embed.a','aarch64-apple-ios-sim/libwang_embed.a')
        'windows-embed'=@('wang_embed.dll','wang_embed.dll.lib','wang_embed.h')
        web=@('wang_embed.wasm','wang_wasm.wasm')
    }
    if ($lock.modules.Count -ne $members.Count) {throw 'Incomplete runtime lock. Use -SdkOnly to restore both official SDK records.'}
    foreach ($id in $members.Keys) {
        $module=$lock.modules[$id]
        $official=$id -in 'windows-embed','web'
        $expected=if ($id -ceq 'windows-embed') {"wang-embed-sdk-$($release.version)-x86_64-pc-windows-msvc.zip"}
            elseif ($id -ceq 'web') {"wang-web-embed-sdk-$($release.version)-wasm32-unknown-unknown.zip"}
            else {"blackengine-$id-wang-$($release.version).zip"}
        if (!$module -or $module.file -cne $expected -or $module.bytes -lt 1 -or $module.bytes -gt 256MB -or
            $module.sha256 -cnotmatch '\A[0-9a-f]{64}\z' -or ($official -and $module.sha256 -cne $release.archives[$expected]) -or
            $module.entries.Count -ne $members[$id].Count) {throw "Invalid module in runtime lock: $id"}
        foreach ($leaf in $members[$id]) {
            $item=$module.entries[$leaf]
            if ($leaf -cnotin $module.entries.Keys -or $item.bytes -lt 1 -or $item.bytes -gt 256MB -or
                $item.sha256 -cnotmatch '\A[0-9a-f]{64}\z') {throw "Invalid $id runtime member: $leaf"}
        }
        # A mobile build can take long enough for an earlier SDK input to
        # change. Verify the staged bytes again immediately before publication.
        if (!$partial -or $id -ceq 'web' -or ($SdkOnly -and $id -ceq 'windows-embed')) {
            Assert-BeRuntimeAsset (Join-Path $stage $module.file) $module
        }
    }
    $body=$lock | ConvertTo-Json -Depth 8
    if (!$UpdateLock -and ($original | ConvertFrom-Json -AsHashtable -DateKind String | ConvertTo-Json -Depth 8) -cne $body) {
        throw 'Generated module hashes differ from the reviewed lock.'
    }
    if ((Get-BeRuntimeHash $compiler) -cne $compilerPin.compilerSha256 -or
        ($compilerPin.Contains('hostSha256') -and (Get-BeRuntimeHash (Join-Path (Split-Path $compiler) $lib)) -cne $compilerPin.hostSha256) -or
        ((Get-BeSdkLock | ConvertTo-Json -Compress -Depth 8) -cne ($release | ConvertTo-Json -Compress -Depth 8)) -or
        [IO.File]::ReadAllText($path) -cne $original) {throw 'Release inputs changed while packing'}
    if ($UpdateLock) {[IO.File]::WriteAllText($pending,$body+[char]10,[Text.UTF8Encoding]::new($false))}
    [IO.Directory]::Move($stage,$Out)
    if ($UpdateLock) {[IO.File]::Move($pending,$path,$true)}
    $body
} finally {
    Close-BeRunCache $run
    if ([IO.File]::Exists($pending)) {[IO.File]::Delete($pending)}
    if ([IO.Directory]::Exists($stage)) {[IO.Directory]::Delete($stage,$true)}
}
