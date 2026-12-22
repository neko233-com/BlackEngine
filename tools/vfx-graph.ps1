#requires -Version 7.7
# Wang prepares and samples the edit. This host owns filesystem identity,
# the writer lease, and the existing GUID tool's same-directory replacement.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Project,
    [Parameter(Mandatory)][string]$Asset,
    [string[]]$Options=@()
)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/wang.ps1"

function Assert-VfxFile([string]$Path,[long]$MaxBytes) {
    $file=Get-Item -LiteralPath $Path -Force
    if ($file.PSIsContainer -or $file.LinkType -or ($file.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
        (!$IsWindows -and ($file.UnixStat.ItemType -ne 'File' -or $file.UnixStat.HardlinkCount -ne 1)) -or
        $file.Length -lt 1 -or $file.Length -gt $MaxBytes) { throw "Linked, empty or oversized VFX input: $Path" }
}

function Invoke-VfxAssetGate([string]$Folder,[string]$Relative,[string]$Identity,[object]$Plan,[byte[]]$Candidate) {
    # Dot-source only in this local scope to reuse the GUID parser and atomic
    # writer. Resolve is read-only and refuses missing or duplicate sidecars.
    $line=. "$PSScriptRoot/asset-guid.ps1" -Project $Folder -Action resolve -Source $Relative
    $hit=$line | ConvertFrom-Json -DateKind String
    if ($hit.path -cne $Relative -or !$hit.guid -or ($Identity -and $hit.guid -cne $Identity)) { throw 'VFX GUID conflict' }
    $path=[IO.Path]::Combine($Folder,$Relative)
    Assert-VfxFile "$Folder/blackengine.project.json" 16384
    Assert-VfxFile "$path.meta" 1024
    Assert-VfxFile $path 65536
    if ($null -ne $Plan) {
        if ((Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -ne $Plan.sha256) { throw 'VFX SHA256 conflict' }
        if ($Plan.mode -ceq 'apply' -and $Plan.sha256 -ne $Plan.candidateSha256) {
            Write-AtomicFile $path $Candidate $true
        }
    }
    return $hit.guid
}

if ($Asset -cnotmatch '\Aassets/(?:[^/]+/)*[^/]+\.vfxgraph\.json\z' -or $Asset.Length -gt 4091 -or [IO.Path]::GetFileName($Asset).Length -gt 250) {
    throw 'Expected assets/.../name.vfxgraph.json'
}
$folder=[IO.Path]::TrimEndingDirectorySeparator($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Project))
$identity=Invoke-VfxAssetGate $folder $Asset '' $null
$engine=Split-Path -Parent $PSScriptRoot
$package=Join-Path $engine 'packages/BlackEngine-VFXGraph'
$built=Invoke-BeBuildBin -Wang (Get-Wang) -Entry "$package/cli/Main.wang" -Root $package -OutDir "$engine/build/vfx-graph" `
    -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 120 -SlotWaitSeconds 25 -RequireOwnership
Push-Location -LiteralPath $folder
try { $lines=@(Invoke-BeProcess $built.Exe.FullName (@($Asset)+$Options) 30 -SlotWaitSeconds 25) }
finally { Pop-Location }
if ($lines.Count -ne 1) { throw 'Missing VFX graph report' }
$plan=$lines[0] | ConvertFrom-Json -AsHashtable -DateKind String
if ($plan.ok -ne $true) { throw "VFX graph: $($plan.error)" }
if ($plan.format -cne 'be.vfxgraph-edit/1' -or $plan.mode -cnotin 'inspect','preview','apply' -or
    $plan.sha256 -notmatch '\A[0-9a-f]{64}\z' -or $plan.candidateSha256 -notmatch '\A[0-9a-f]{64}\z') {
    throw 'Unexpected VFX graph report'
}
$lease=$null
$payloadBytes=$null
try {
    if ($plan.mode -ceq 'apply') {
        if ($Options -cnotcontains '--apply' -or $Options -cnotcontains '--expect' -or $plan.payload -isnot [string]) {
            throw 'Explicit VFX apply required'
        }
        $payloadBytes=[Text.UTF8Encoding]::new($false,$true).GetBytes($plan.payload)
        if ($payloadBytes.Length -gt 65536 -or [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($payloadBytes)) -ne $plan.candidateSha256) {
            throw 'VFX candidate SHA256 mismatch'
        }
        $plan.Remove('payload')
        $lease=[IO.FileStream]::new("$folder/.be-vfx.lock",'CreateNew','ReadWrite','None',4096,[IO.FileOptions]::DeleteOnClose)
    }
    $null=Invoke-VfxAssetGate $folder $Asset $identity $plan $payloadBytes
} finally { if ($lease) { $lease.Dispose() } }
$plan.asset=$Asset
$plan.guid=$identity
$plan | ConvertTo-Json -Depth 8 -Compress
