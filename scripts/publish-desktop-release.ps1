#requires -Version 7.7
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidatePattern('^\d+\.\d+\.\d+$')][string]$Version,
    [Parameter(Mandatory)][string]$Windows,
    [Parameter(Mandatory)][string]$Mac,
    [ValidatePattern('^[a-f0-9]{40}$')][string]$BuildCommit,
    [ValidatePattern('^[1-9][0-9]{0,18}$')][string]$WindowsRun,
    [switch]$Publish
)
$ErrorActionPreference='Stop'
if ([bool]$BuildCommit -ne [bool]$WindowsRun) {throw 'Specify BuildCommit and WindowsRun together'}
$root=Split-Path -Parent $PSScriptRoot
$Windows=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Windows)
$Mac=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Mac)
$repository='neko233-com/BlackEngine'
$origin="https://github.com/$repository"
$tag="v$Version"
. "$PSScriptRoot/guard.ps1"

function Read-HostedRelease {
    Invoke-BeProcess $gh @('release','view',$tag,'--repo',$repository,'--json','assets,isDraft,tagName,targetCommitish') 60 |
        ConvertFrom-Json -AsHashtable
}

function Get-PublishedTagCommit {
    $rows=@(Invoke-BeProcess $git @('ls-remote','--tags','origin',"refs/tags/$tag","refs/tags/$tag^{}") 60)
    $direct=''
    foreach ($line in $rows) {
        if ($line -cmatch '^([a-f0-9]{40})\s+refs/tags/[^\s]+(\^\{\})?$') {
            $sha=$Matches[1]
            if ($line.EndsWith('^{}')) { return $sha }
            $direct=$sha
        } else { throw "Unexpected Git tag response for $tag" }
    }
    return $direct
}

function Confirm-HostedAssets($Release,$Expected) {
    if ($Release.tagName -cne $tag -or $Release.targetCommitish -cne $head) {
        throw 'The GitHub release points to another source revision'
    }
    $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($asset in $Release.assets) {
        if (!$Expected.ContainsKey($asset.name) -or !$seen.Add($asset.name)) {
            throw "Unexpected GitHub release asset: $($asset.name)"
        }
        $file=$Expected[$asset.name]
        if ($asset.size -ne $file.bytes -or $asset.digest -cne "sha256:$($file.sha256)") {
            throw "GitHub release asset differs from the verified file: $($asset.name)"
        }
    }
    foreach ($name in $Expected.Keys) {
        if (!$seen.Contains($name)) { $Expected[$name].path }
    }
}

$run=New-BeRunCache
Push-Location -LiteralPath $root
try {
    $receipt=Join-Path $run.FullName 'SHA256SUMS.txt'
    $verified=& "$PSScriptRoot/verify-desktop-release.ps1" -Version $Version -Windows $Windows -Mac $Mac -Out $receipt |
        ConvertFrom-Json -AsHashtable
    if (!$verified.ok -or $verified.files.Count -ne 3) { throw 'Expected a verified desktop artifact set' }
    $expected=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
    foreach ($file in $verified.files) {
        $folder=if ($file.name.EndsWith('-macos-arm64.zip')) {$Mac} else {$Windows}
        $file.path=(Get-Item -LiteralPath (Join-Path $folder $file.name)).FullName
        $expected.Add($file.name,$file)
    }
    $expected.Add('SHA256SUMS.txt',@{path=$receipt;bytes=(Get-Item -LiteralPath $receipt).Length
        sha256=(Get-FileHash -LiteralPath $receipt -Algorithm SHA256).Hash.ToLowerInvariant()})
    if (!$Publish) {
        [ordered]@{ok=$true;version=$Version;files=@($expected.Keys);published=$false} | ConvertTo-Json -Compress
        return
    }

    $git=(Get-Command git -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
    $gh=(Get-Command gh -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
    $branch=Invoke-BeProcess $git @('branch','--show-current') 30
    $readOrigin=Invoke-BeProcess $git @('remote','get-url','origin') 30
    $writeOrigin=Invoke-BeProcess $git @('remote','get-url','--push','origin') 30
    if ($branch -cne 'main' -or $readOrigin -cne $origin -or $writeOrigin -cne $origin) {
        throw "Release requires the public $repository main checkout"
    }
    $head=Invoke-BeProcess $git @('rev-parse','HEAD') 30
    if ($head -cnotmatch '^[a-f0-9]{40}$') {throw 'Cannot identify the release commit'}
    $info=Invoke-BeProcess $gh @('api',"repos/$repository") 60 | ConvertFrom-Json -AsHashtable
    $remote=Invoke-BeProcess $gh @('api',"repos/$repository/commits/main",'--jq','.sha') 60
    if ($info.visibility -cne 'public' -or $info.default_branch -cne 'main' -or $remote -cne $head) {
        throw 'The reviewed source must be present on the public main branch before publishing'
    }
    if ($BuildCommit) {
        # Both hosts build a fixed revision. Never label prebuilt assets with
        # the next main commit if another developer pushed during packaging.
        $job=Invoke-BeProcess $gh @('api',"repos/$repository/actions/runs/$WindowsRun") 60 | ConvertFrom-Json -AsHashtable
        if ($job.head_branch -cne 'main' -or $job.head_sha -cne $BuildCommit -or
            $job.head_repository.full_name -cne $repository -or $job.event -cne 'workflow_dispatch' -or
            $job.path -cne '.github/workflows/windows-desktop.yml' -or $job.conclusion -cne 'success') {
            throw 'Expected successful native Windows packaging of the reviewed main commit'
        }
        $null=Invoke-BeProcess $git @('merge-base','--is-ancestor',$BuildCommit,$head) 30
        $head=$BuildCommit
    }
    $tagCommit=Get-PublishedTagCommit
    if ($tagCommit -and $tagCommit -cne $head) { throw "Remote $tag points to another commit" }

    $toml=(Invoke-BeProcess $git @('show',"${head}:wang.toml") 30) -join "`n"
    if ($toml -cnotmatch ('(?m)^version\s*=\s*"'+[regex]::Escape($Version)+'"\s*$')) {
        throw "The reviewed source version does not match $tag"
    }
    $changelog=(Invoke-BeProcess $git @('show',"${head}:CHANGELOG.md") 30) -join "`n"
    $section=[regex]::Match($changelog,'(?ms)^## '+[regex]::Escape($Version)+'[ \t]*\r?\n(.*?)(?=^## |\z)')
    if (!$section.Success -or !$section.Groups[1].Value.Trim()) { throw "The reviewed changelog has no notes for $Version" }
    $notes=Join-Path $run.FullName 'release-notes.md'
    [IO.File]::WriteAllText($notes,$section.Groups[1].Value.Trim()+"`n")

    $listed=@(Invoke-BeProcess $gh @('release','list','--repo',$repository,'--limit','100','--json','tagName,isDraft,isLatest') 60 |
        ConvertFrom-Json -AsHashtable)
    $latest=$listed | Where-Object isLatest | Select-Object -First 1
    if ($latest.tagName -match '^v(\d+\.\d+\.\d+)$' -and [version]$Version -lt [version]$Matches[1]) {
        throw "Refusing to replace the latest release $($latest.tagName) with $tag"
    }
    if (!($listed | Where-Object tagName -CEQ $tag)) {
        $paths=@($expected.Values | ForEach-Object path)
        Invoke-BeProcess $gh (@('release','create',$tag,'--repo',$repository,'--draft',
            '--target',$head,'--title',"BlackEngine $Version",'--notes-file',$notes)+$paths) 900 | Out-Null
    }
    $release=Read-HostedRelease
    $missing=@(Confirm-HostedAssets $release $expected)
    if ($missing.Count -and !$release.isDraft) {throw 'The published release is missing required assets'}
    if ($missing.Count) {
        Invoke-BeProcess $gh (@('release','upload',$tag,'--repo',$repository)+$missing) 900 | Out-Null
        $release=Read-HostedRelease
        if (@(Confirm-HostedAssets $release $expected).Count) {throw 'Some verified release assets are still missing'}
    }
    if ($release.isDraft) {
        $tagCommit=Get-PublishedTagCommit
        if ($tagCommit -and $tagCommit -cne $head) { throw "Remote $tag changed before publishing" }
        Invoke-BeProcess $gh @('release','edit',$tag,'--repo',$repository,'--draft=false','--latest') 90 | Out-Null
    }
    $release=Read-HostedRelease
    if ($release.isDraft -or @(Confirm-HostedAssets $release $expected).Count -or (Get-PublishedTagCommit) -cne $head) {
        throw 'GitHub did not publish the verified release and tag'
    }
    [ordered]@{ok=$true;version=$Version;commit=$head;files=@($expected.Keys);published=$true
        url="https://github.com/$repository/releases/tag/$tag"} | ConvertTo-Json -Compress
} finally {
    Pop-Location
    Close-BeRunCache $run
}
