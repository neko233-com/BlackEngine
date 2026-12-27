#requires -Version 7.7
# Read-only native FBX 7400 inspection and stopped pose preflight.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Model,
    [string]$Motion,
    [ValidateRange(0.0,86400.0)][double]$SampleSeconds=0.0
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/wang.ps1"
$root=Split-Path -Parent $PSScriptRoot
$wang=Get-Wang
$sandbox=$env:WANG_SANDBOX

function Resolve-FbxInput([string]$Path) {
    $full=[IO.Path]::GetFullPath($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path))
    $leaf=Get-Item -LiteralPath $full -Force
    if ($leaf -isnot [IO.FileInfo] -or $leaf.Extension -ine '.fbx' -or $leaf.Length -lt 27 -or $leaf.Length -gt 64MB) {
        throw 'Expected a binary .fbx file between 27 bytes and 64 MiB'
    }
    $cursor=$leaf
    while ($cursor) {
        if ($cursor.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Linked FBX input or directory' }
        $cursor=if ($cursor -is [IO.DirectoryInfo]) { $cursor.Parent } else { $cursor.Directory }
    }
    if ($sandbox) {
        $fence=[IO.Path]::GetFullPath($sandbox,(Get-Location).Path)
        $relative=[IO.Path]::GetRelativePath($fence,$full).Replace('\','/')
        if ([IO.Path]::IsPathRooted($relative) -or $relative -ceq '..' -or $relative.StartsWith('../')) {
            throw 'FBX source lies outside WANG_SANDBOX'
        }
    }
    return $full
}

function Copy-FbxSnapshot([string]$Source,[string]$Destination) {
    $read=[IO.File]::Open($Source,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
    try {
        if ($read.Length -lt 27 -or $read.Length -gt 64MB) { throw 'FBX source size changed during staging' }
        $data=[byte[]]::new($read.Length)
        $read.ReadExactly($data,0,$data.Length)
        if ($read.ReadByte() -ne -1) { throw 'FBX source grew during staging' }
    } finally { $read.Dispose() }
    [IO.File]::WriteAllBytes($Destination,$data)
    return [Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData($data))
}

$modelPath=Resolve-FbxInput $Model
$motionPath=if ($Motion) { Resolve-FbxInput $Motion } else { '' }
$run=New-BeRunCache
try {
    $work=$run.FullName
    $modelHash=Copy-FbxSnapshot $modelPath "$work/model.fbx"
    $clip='-'
    $motionHash=''
    if ($motionPath) {
        $clip='motion.fbx'
        $motionHash=Copy-FbxSnapshot $motionPath "$work/$clip"
    }
    $binary=Invoke-BeBuildBin -Wang $wang -Entry "$root/src/tools/FbxInspect.wang" -OutDir "$work/bin" `
        -RequireOwnership -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 180
    $lines=[Collections.Generic.List[string]]::new()
    Push-Location -LiteralPath $work
    try {
        $env:WANG_SANDBOX=$work
        Invoke-BeProcess $binary.Exe @('model.fbx',$clip,$SampleSeconds.ToString('R',[Globalization.CultureInfo]::InvariantCulture)) 60 -SlotWaitSeconds 20 |
            ForEach-Object { $lines.Add($_) }
    } catch { throw ($_.Exception.Message+"`n"+($lines -join "`n")) }
    finally { Pop-Location; $env:WANG_SANDBOX=$sandbox }
    if ($lines.Count -ne 1) { throw 'Expected one FBX preview response' }
    $result=$lines[0] | ConvertFrom-Json -AsHashtable -DateKind String
    if ($result.format -cne 'blackengine.fbx-preview/1' -or !$result.ok) { throw 'Invalid FBX preview response' }
    $result.modelSha256=$modelHash
    if ($motionHash) { $result.motionSha256=$motionHash }
    $result | ConvertTo-Json -Depth 8 -Compress
} finally { Close-BeRunCache $run }
