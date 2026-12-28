#requires -Version 7.7
# Windows Full authoring SDK. Dot-source after tools/bootstrap/runtime.ps1.
# The ABI header is fixed. SDK receipts bind the pinned compiler by digest.
function Get-BeWindowsEmbedPin {
    $wangRelease=Get-Content -LiteralPath "$PSScriptRoot/../../editor/wang-release.json" -Raw|ConvertFrom-Json -AsHashtable
    if($wangRelease.abi -ne 2 -or $wangRelease.headerSha256 -cnotmatch '\A[a-f0-9]{64}\z'){
        throw 'Missing Wang release ABI or header checksum'
    }
    [pscustomobject]@{
        target='x86_64-pc-windows-msvc'
        abi=2
        headerSha256=$wangRelease.headerSha256
    }
}

# Rust prints the static MSVC runtime as a directive. Convert only this
# one known spelling to a library. Never forward free-form linker options.
function ConvertTo-BeWindowsLinkLibraries([string]$Line) {
    if (!$Line.Trim()) {throw 'Missing Windows Wang Embed link requirements'}
    foreach ($token in ($Line.Trim() -split '\s+')) {
        if ($token -imatch '\A[-/]defaultlib:libcmt(?:\.lib)?\z') {
            'libcmt.lib'
        } elseif ($token -cmatch '\A[A-Za-z0-9_]{1,80}\.lib\z') {
            $token
        } else {
            throw "Unexpected Windows Wang Embed link requirement: $token"
        }
    }
}

function Test-BeWindowsEmbedPublisherHeader([string]$Header) {
    return ($Header -cmatch '(?m)^[ \t]*int32_t[ \t]+wang_embed_enable_signed_updates\s*\(' -and
        $Header -cmatch '(?m)^[ \t]*int32_t[ \t]+wang_embed_apply_signed_update\s*\(' -and
        $Header -cmatch '(?m)^[ \t]*uint64_t[ \t]+wang_embed_signed_update_epoch\s*\(')
}

function New-BeWindowsEmbedMetadata([string]$Commit,[string]$Version,[string]$CompilerHash,[string]$LibraryHash,[long]$Bytes,[string[]]$Libraries,[switch]$PublisherArchives,[string]$CompilerVersion='') {
    $pin=Get-BeWindowsEmbedPin
    if ($Commit -cnotmatch '\A[0-9a-f]{40}\z' -or $Version -cnotmatch '\A\d{1,9}\.\d{1,9}\.\d{1,9}\z') {throw 'Invalid Windows Embed revision'}
    if ($CompilerHash -cnotmatch '\A[a-f0-9]{64}\z' -or $LibraryHash -cnotmatch '\A[a-f0-9]{64}\z' -or
        $Bytes -lt 1024 -or $Bytes -gt 512MB -or !$Libraries -or $Libraries.Count -gt 128) {
        throw 'Invalid Windows Embed digest, size or dependency count'
    }
    foreach ($name in $Libraries) {
        if ($name -cnotmatch '\A[A-Za-z0-9_]{1,80}\.lib\z') {throw 'Invalid Windows Embed system library name'}
    }
    # Do not serialize the compiler's local build receipt, paths or environment.
    $record=[ordered]@{format='be.windows-embed-sdk/1';target=$pin.target;abi=$pin.abi;version=$Version
        commit=$Commit;compilerSha256=$CompilerHash;headerSha256=$pin.headerSha256
        library='wang_embed.lib';bytes=$Bytes;sha256=$LibraryHash;nativeLibraries=$Libraries}
    if($PublisherArchives){$record.publisherArchives=$true}
    if($CompilerVersion){
        if($CompilerVersion -cne $Version){throw 'Windows Embed requires the same release as the compiler'}
        $record.compilerVersion=$CompilerVersion
    }
    $record | ConvertTo-Json -Compress
}

function Read-BeWindowsEmbedSdk([string]$Root,[string]$Wang,[string]$ExpectedVersion='',[string]$ExpectedCommit='',[switch]$RequirePublisherArchives,[string]$ExpectedCompilerVersion='',[switch]$InventoryOnly) {
    $pin=Get-BeWindowsEmbedPin
    $paths=@('sdk/windows-x64/windows-embed.json','sdk/windows-x64/wang_embed.lib',
        'tools/ios/WangEmbed.h')
    foreach ($name in @('distribution.json')+$paths) {
        $entry=Join-Path $Root $name
        Assert-BeRuntimePath $entry
        if (![IO.File]::Exists($entry)) {throw "Missing Windows Embed SDK input: $name"}
    }
    $index=Join-Path $Root 'distribution.json'
    $receipt=Join-Path $Root $paths[0]
    $file=Get-Item -LiteralPath (Join-Path $Root $paths[1]) -Force
    if (([IO.FileInfo]$index).Length -gt 1MB -or ([IO.FileInfo]$receipt).Length -gt 16384 -or
        $file.Length -lt 1024 -or $file.Length -gt 512MB) {throw 'Invalid Windows Embed SDK sizes'}
    $utf8=[Text.UTF8Encoding]::new($false,$true)
    $distribution=$utf8.GetString([IO.File]::ReadAllBytes($index))
    $options=[Text.Json.JsonDocumentOptions]::new()
    $options.AllowDuplicateProperties=$false
    $options.MaxDepth=5
    $doc=[Text.Json.JsonDocument]::Parse($distribution,$options)
    try {
        $plan=$doc.RootElement
        if ($plan.GetProperty('schema').GetString() -cne 'be.desktop-distribution/1' -or
            $plan.GetProperty('target').GetString() -cne 'windows-x64' -or $plan.GetProperty('profile').GetString() -cne 'Full') {
            throw 'Expected a Windows x64 Full installation'
        }
        $files=$plan.GetProperty('files')
        $hashes=@(foreach ($name in $paths) {
            $digest=Get-BeRuntimeHash (Join-Path $Root $name)
            if ($digest -cne $files.GetProperty($name).GetString()) {throw "Windows Embed SDK file mismatch: $name"}
            $digest
        })
        $hashes+=Get-BeWindowsCompilerDigest $Root $files
    } finally { $doc.Dispose() }
    if ($hashes[2] -cne $pin.headerSha256 -or (!$InventoryOnly -and (Get-BeRuntimeHash $Wang) -cne $hashes[3])) {
        throw 'Windows Embed SDK header or selected compiler differs from the installation'
    }
    $json=$utf8.GetString([IO.File]::ReadAllBytes($receipt))
    $record=$json | ConvertFrom-Json -AsHashtable -DateKind String
    $publisherArchives=$record.Contains('publisherArchives')
    if($publisherArchives -and ($record.publisherArchives -isnot [bool] -or !$record.publisherArchives)){
        throw 'Invalid Windows Embed publisher-archives capability'
    }
    if (($ExpectedVersion -and $ExpectedVersion -cne $record.version) -or ($ExpectedCommit -and $ExpectedCommit -cne $record.commit)) {
        throw 'Unexpected Windows Embed source or compiler version'
    }
    $compilerVersion=if($record.ContainsKey('compilerVersion')){[string]$record.compilerVersion}else{''}
    $boundVersion=if($compilerVersion){$compilerVersion}else{$record.version}
    if($ExpectedCompilerVersion -and $ExpectedCompilerVersion -cne $boundVersion){throw 'Unexpected Windows Embed compiler version'}
    $expected=New-BeWindowsEmbedMetadata $record.commit $record.version $hashes[3] $hashes[1] $file.Length $record.nativeLibraries -PublisherArchives:$publisherArchives -CompilerVersion $compilerVersion
    if ($json -cne $expected) {throw 'Windows Embed SDK metadata mismatch'}
    if($publisherArchives -and !(Test-BeWindowsEmbedPublisherHeader ($utf8.GetString([IO.File]::ReadAllBytes((Join-Path $Root $paths[2])))))){
        throw 'Windows Embed publisher-archives receipt requires the protected ABI in the approved header'
    }
    if($RequirePublisherArchives -and !$publisherArchives){
        throw '[blocked] The installed Windows Embed SDK does not carry a verified publisher-archives capability.'
    }
    $stream=$file.OpenRead()
    try {
        $prefix=[byte[]]::new(8)
        $stream.ReadExactly($prefix,0,8)
        if ([Convert]::ToHexString($prefix) -cne '213C617263683E0A') {throw 'Expected an MSVC static archive'}
    } finally { $stream.Dispose() }
    # Only the in-memory linker input uses the absolute local path.
    $record.library=$file.FullName
    $record.publisherArchives=$publisherArchives
    [pscustomobject]$record
}
