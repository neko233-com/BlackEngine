#requires -Version 7.7
using namespace System.Security.Cryptography
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Project,
    [Parameter(Mandatory)][string]$Timeline,
    [Parameter(Mandatory)][ECDsa]$Signer,
    [Parameter(Mandatory)][ValidateRange(1,2147483647)][int]$Version,
    [Parameter(Mandatory)][string]$OutDir,
    [ValidatePattern('\A[a-z][a-z0-9_-]{0,31}\z')][string]$Channel = 'main'
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$engine = Split-Path -Parent $PSScriptRoot
. "$engine/scripts/guard.ps1"

$ascii = [Text.Encoding]::ASCII
$utf8 = [Text.UTF8Encoding]::new($false,$true)
$signFormat = [DSASignatureFormat]::IeeeP1363FixedFieldConcatenation
$hashAlgorithm = [HashAlgorithmName]::SHA256
$indexPattern = '\A(BEPRES1:([a-z][a-z0-9_-]{0,31}):([1-9][0-9]{0,9}):([1-9][0-9]{0,6}):[a-f0-9]{64}:([1-9][0-9]{0,6}):[a-f0-9]{64}:([1-9][0-9]{0,3}):[a-f0-9]{64}):([A-Za-z0-9+/]{86}==)\z'
if ($Channel -cnotmatch '\A[a-z][a-z0-9_-]{0,31}\z') { throw 'Expected a lower-case presentation channel' }
if ($Signer.ExportParameters($false).Curve.Oid.Value -ne '1.2.840.10045.3.1.7') { throw 'Expected a P-256 signer' }

function Assert-PlainItem([IO.FileSystemInfo]$Item, [bool]$Directory) {
    if ($Item.PSIsContainer -ne $Directory -or $Item.LinkType -or ($Item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "Expected an unlinked $(if($Directory){'directory'}else{'file'}): $($Item.FullName)"
    }
}

function Read-BoundedFile([string]$Path, [int]$Limit) {
    Assert-PlainItem (Get-Item -LiteralPath $Path -Force) $false
    $stream = [IO.File]::Open($Path, 'Open', 'Read', 'Read')
    try {
        if ($stream.Length -lt 1 -or $stream.Length -gt $Limit) { throw "Invalid presentation file size: $Path" }
        $bytes = [byte[]]::new($stream.Length)
        $stream.ReadExactly($bytes,0,$bytes.Length)
        if ($stream.ReadByte() -ne -1) { throw "Presentation file grew while reading: $Path" }
        return ,$bytes
    } finally { $stream.Dispose() }
}

function Read-ProjectAsset([string]$RelativePath, [int]$Limit) {
    $parts = $RelativePath.Split('/')
    if ($parts.Count -lt 2 -or $RelativePath.Length -gt 512 -or $parts[0] -cne 'assets' -or
        $RelativePath -cmatch '[\\:\x00-\x1f\x7f]') { throw 'Presentation inputs must be under project assets/' }
    $path = $Project
    for ($i = 0; $i -lt $parts.Count; $i++) {
        $part = $parts[$i]
        if (!$part -or $part -in '.', '..' -or $part.EndsWith('.') -or $part.EndsWith(' ')) { throw 'Invalid presentation asset path' }
        $path = Join-Path $path $part
        if ($i + 1 -lt $parts.Count) { Assert-PlainItem (Get-Item -LiteralPath $path -Force) $true }
    }
    return ,(Read-BoundedFile $path $Limit)
}

function Get-Digest([byte[]]$Bytes) {
    return [Convert]::ToHexStringLower([SHA256]::HashData($Bytes))
}

function Write-ReleaseFile([string]$Name, [byte[]]$Bytes, [bool]$Overwrite) {
    $destination = Join-Path $directory $Name
    $temporary = Join-Path $directory ('.presentation-' + [guid]::NewGuid().ToString('N'))
    try {
        $stream = [IO.File]::Open($temporary, 'CreateNew', 'Write', 'None')
        try { $stream.Write($Bytes); $stream.Flush($true) }
        finally { $stream.Dispose() }
        [IO.File]::Move($temporary, $destination, $Overwrite)
    } finally { [IO.File]::Delete($temporary) }
}

$projectItem = Get-Item -LiteralPath $Project -Force
Assert-PlainItem $projectItem $true
$Project = $projectItem.FullName
$applicationId = (& "$PSScriptRoot/player-identity.ps1" -Project $Project).applicationId
$domain = "BEP1:${applicationId}:"
$suffix = '.cinematic.json'
if (!$Timeline.EndsWith($suffix,[StringComparison]::Ordinal) -or $Timeline.Length -le $suffix.Length) {
    throw 'Timeline must name a project-relative .cinematic.json file'
}
$director = $Timeline.Substring(0,$Timeline.Length-$suffix.Length) + '.director.json'
$assets = @(
    @{path=$Timeline; stage='timeline.cinematic.json'; limit=1MB}
    @{path=$director; stage='story.director.json'; limit=1MB}
    @{path='assets/post.json'; stage='post.json'; limit=4096}
)

$run = New-BeRunCache
try {
    foreach ($asset in $assets) {
        $asset.bytes = Read-ProjectAsset $asset.path $asset.limit
        $null = $utf8.GetCharCount($asset.bytes)
        $asset.hash = Get-Digest $asset.bytes
        [IO.File]::WriteAllBytes((Join-Path $run.FullName $asset.stage),$asset.bytes)
    }
    $build = Invoke-BeBuildBin -Wang (Get-Wang) -Root $engine -Entry "$engine/src/tools/ValidatePresentation.wang" `
        -OutDir (Join-Path $run.FullName 'bin') -TimeoutSeconds 150 -SlotWaitSeconds 30 -RequireOwnership `
        -ExtraArgs @('--backend','native','--no-plugins')
    $diagnostics = Join-Path $run.FullName 'validation-errors.txt'
    Push-Location -LiteralPath $run.FullName
    try { $null = Invoke-BeProcess $build.Exe.FullName @() 60 -SlotWaitSeconds 30 -ErrorFile $diagnostics }
    catch {
        $reason = if (Test-Path -LiteralPath $diagnostics) { Get-Content -LiteralPath $diagnostics -Tail 8 }
        if ($reason) { throw "Presentation validation failed: $($reason -join [char]10)" }
        throw
    }
    finally { Pop-Location }
} finally { Close-BeRunCache $run }

$directory = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutDir)
$null = [IO.Directory]::CreateDirectory($directory)
Assert-PlainItem (Get-Item -LiteralPath $directory -Force) $true
$lockPath = Join-Path $directory '.presentation-publish.lock'
if (Test-Path -LiteralPath $lockPath) { Assert-PlainItem (Get-Item -LiteralPath $lockPath -Force) $false }
$lock = [IO.File]::Open($lockPath, 'OpenOrCreate', 'Write', 'None')
try {
    $index = Join-Path $directory 'presentation.txt'
    if (Test-Path -LiteralPath $index) {
        $previous = $ascii.GetString((Read-BoundedFile $index 512))
        if ($previous -cnotmatch $indexPattern) { throw 'Invalid previous presentation index' }
        if ($Matches[2] -cne $Channel) { throw 'Presentation channel does not match the output directory' }
        $previousVersion = [long]$Matches[3]
        if ($previousVersion -gt [int]::MaxValue -or [int]$Matches[4] -gt 1MB -or
            [int]$Matches[5] -gt 1MB -or [int]$Matches[6] -gt 4096) { throw 'Invalid previous presentation index' }
        $signature = [Convert]::FromBase64String($Matches[7])
        if ([Convert]::ToBase64String($signature) -cne $Matches[7] -or
            !$Signer.VerifyData($ascii.GetBytes($domain+$Matches[1]),$signature,$hashAlgorithm,$signFormat)) {
            throw 'Presentation release signature does not match the project or key'
        }
        if ($previousVersion -ge $Version) { throw 'Presentation version must increase' }
    }
    $fields = foreach ($asset in $assets) { $asset.bytes.Length; $asset.hash }
    $body = (@('BEPRES1',$Channel,$Version) + $fields) -join ':'
    foreach ($asset in $assets) {
        $name = "$($asset.hash).bepres"
        $object = Join-Path $directory $name
        if (Test-Path -LiteralPath $object) {
            if ((Get-Digest (Read-BoundedFile $object $asset.limit)) -cne $asset.hash) { throw "Corrupt presentation object: $name" }
        } else { Write-ReleaseFile $name $asset.bytes $false }
    }
    if ((& "$PSScriptRoot/player-identity.ps1" -Project $Project).applicationId -cne $applicationId) {
        throw 'Project identity changed during presentation publish'
    }
    foreach ($asset in $assets) {
        if ((Get-Digest (Read-ProjectAsset $asset.path $asset.limit)) -cne $asset.hash) {
            throw "Presentation input changed during publish: $($asset.path)"
        }
    }
    $signature = $Signer.SignData($ascii.GetBytes($domain+$body),$hashAlgorithm,$signFormat)
    # Immutable objects are visible before the signed index points to them.
    Write-ReleaseFile 'presentation.txt' ($ascii.GetBytes($body + ':' + [Convert]::ToBase64String($signature))) $true
    [ordered]@{ok=$true;applicationId=$applicationId;channel=$Channel;revision=$Version;index=$index} | ConvertTo-Json -Compress
} finally { $lock.Dispose() }
