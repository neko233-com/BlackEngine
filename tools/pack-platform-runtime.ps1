#requires -Version 7.7
# Maintainer entry. Publish these archives separately from the desktop ZIP.
param([Parameter(Mandatory)][string]$Out,[switch]$UpdateLock,[switch]$WebOnly)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/wang.ps1"
$release=Get-BeSdkLock
. "$PSScriptRoot/../editor/tools/resolve-compiler.ps1"
. "$PSScriptRoot/../web/embed-sdk.ps1"
$web=Get-BeWebSdk (Resolve-PublishedEditorCompiler)
if($web.source -cne $release.commit){throw 'Web SDK commit differs from Wang release'}
$path="$PSScriptRoot/../platforms/runtime.lock.json"
if($WebOnly){
    $lock=Get-Content -LiteralPath $path -Raw|ConvertFrom-Json -AsHashtable
    if($lock.commit -cne $release.commit -or $lock.version -cne $release.version){throw 'Stale runtime lock'}
    $targets=@('web')
}else{
$apple=& "$PSScriptRoot/apple/build-embed.ps1" -Action Status | ConvertFrom-Json
$android=& "$PSScriptRoot/android/build-embed.ps1" -Action status | ConvertFrom-Json
if (!$apple.installed -or !$android.verified -or $apple.tagCommit -cne $release.commit -or
    $android.wangReleaseCommit -cne $release.commit -or $apple.publisherArchives -or $android.publisherArchives) {
    throw 'Prepare verified release Embed libraries for Apple and Android before packing.'
}
$lock=[ordered]@{format='be.platform-runtime/1';version=$release.version;commit=$release.commit;abi=$release.abi
    headerSha256=$release.headerSha256;macOS=$apple.macosRuntime.sha256;modules=[ordered]@{}}
$targets=@('android','ios','web')
}
if ([IO.Path]::Exists($Out)) {throw 'Choose a fresh platform output directory'}
$dir=[IO.Directory]::CreateDirectory($Out).FullName
foreach ($target in $targets) {
    $sources=[ordered]@{}
    if ($target -eq 'web'){
        $sources['wang_wasm.wasm']=$web.gameplay
        $sources['wang_embed.wasm']=$web.embed
    } elseif ($target -eq 'ios') {
        foreach ($row in $apple.targets) {
            if ($row.triple -like '*-ios*') { $sources["$($row.triple)/libwang_embed.a"]=$row.library }
        }
    } else {
        foreach ($row in $android.libraries) { $sources["$($row.abi)/libwang_embed.so"]=$row.libraryPath }
    }
    if ($sources.Count -ne 2) {throw "Incomplete module: $target"}
    $leaf="blackengine-$target-wang-$($release.version).zip"
    $zip=[IO.Compression.ZipFile]::Open("$dir/$leaf",'Create')
    $entries=[ordered]@{}
    try {
        foreach ($name in $sources.Keys | Sort-Object) {
            $file=Get-Item -LiteralPath $sources[$name]
            $entry=$zip.CreateEntry($name,[IO.Compression.CompressionLevel]::Optimal)
            $entry.LastWriteTime=[DateTimeOffset]::new(2000,1,1,0,0,0,[TimeSpan]::Zero)
            $stream=$entry.Open()
            $source=$file.OpenRead()
            try {$source.CopyTo($stream)} finally {$source.Dispose();$stream.Dispose()}
            $entries[$name]=[ordered]@{bytes=$file.Length;sha256=Get-BeSha256File $file.FullName}
        }
    } finally {$zip.Dispose()}
    $lock.modules[$target]=[ordered]@{file=$leaf;bytes=(Get-Item "$dir/$leaf").Length;sha256=Get-BeSha256File "$dir/$leaf";entries=$entries}
}
$body=$lock|ConvertTo-Json -Depth 8
if ($UpdateLock) { [IO.File]::WriteAllText($path,$body+[char]10) }
elseif ([IO.File]::ReadAllText($path).Trim() -cne $body) { throw 'Generated module hashes differ from the reviewed lock.' }
$body
