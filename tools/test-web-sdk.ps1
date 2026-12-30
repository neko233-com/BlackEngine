#requires -Version 7.7
[CmdletBinding()]
param([Parameter(Mandatory)][string]$VerifiedArchive,[Parameter(Mandatory)][string]$VerifiedCompiler)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../scripts/guard.ps1"
$lease=New-BeRunCache
$root=$lease.FullName
$tool=Join-Path $PSScriptRoot 'web-sdk.ps1'
function Require-Refusal([scriptblock]$Action,[string]$Reason){
    try{$null=& $Action}catch{if($_.Exception.Message -match $Reason){return};throw}
    throw "Expected Web SDK refusal: $Reason"
}
function Check-NoCache([string]$Path){
    if([IO.Directory]::Exists("$Path/web-sdk") -and @(Get-ChildItem -LiteralPath "$Path/web-sdk" -Force).Count){throw 'Unexpected partial Web SDK cache'}
}
try{
    $cache=Join-Path $root 'verified'
    $params=@{Root=$cache;WangExe=$VerifiedCompiler}
    $empty=& $tool @params -Action Status | ConvertFrom-Json -AsHashtable
    if($empty.installed -or [IO.Path]::Exists($cache)){throw 'Status created cache'}
    Require-Refusal {& $tool @params -Action Require} 'not installed'
    Require-Refusal {& $tool @params -Action Install} 'explicit absolute local'
    $bad="$root/wrong.zip"
    [IO.File]::Copy($VerifiedArchive,$bad)
    $stream=[IO.File]::Open($bad,'Open','ReadWrite','None')
    try{$stream.Position=32;$old=$stream.ReadByte();$stream.Position=32;$stream.WriteByte([byte]($old -bxor 1))}finally{$stream.Dispose()}
    Require-Refusal {& $tool @params -Action Install -Archive $bad} 'archive hash mismatch'
    Check-NoCache $cache
    $short="$root/short.zip";[IO.File]::WriteAllBytes($short,[byte[]]@(1,2,3))
    Require-Refusal {& $tool @params -Action Install -Archive $short} 'archive size mismatch'
    Check-NoCache $cache
    # Duplicate-member archive is not the official exact artifact and must be
    # refused before any extraction or publication, even if otherwise valid ZIP.
    $duplicate="$root/duplicate.zip"
    $zip=[IO.Compression.ZipFile]::Open($duplicate,'Create')
    try{
        foreach($name in @('LICENSE','LICENSE')){
            $entry=$zip.CreateEntry($name);$s=$entry.Open()
            try{$s.WriteByte(65)}finally{$s.Dispose()}
        }
    }finally{$zip.Dispose()}
    # Same official byte count cannot hide a duplicate ZIP behind the size guard.
    $stream=[IO.File]::Open($duplicate,'Open','Write','None')
    try{$stream.SetLength([IO.FileInfo]::new($VerifiedArchive).Length)}finally{$stream.Dispose()}
    Require-Refusal {& $tool @params -Action Install -Archive $duplicate} 'archive hash mismatch'
    Check-NoCache $cache
    $good=& $tool @params -Action Install -Archive $VerifiedArchive | ConvertFrom-Json -AsHashtable
    $status=& $tool @params -Action Status | ConvertFrom-Json -AsHashtable
    $required=& $tool @params -Action Require | ConvertFrom-Json -AsHashtable
    foreach($v in @($good,$status,$required)){
        if(!$v.installed -or $v.root -cne $good.root -or $v.source -cne '4491d07a67493b749f6df4d2ac8d5968e13a9c49' -or
           $v.abi -ne 2 -or $v.globalComplete -ne $false -or $v.archiveSha256 -cne '71f76b529febf01092276586c814b6ac6d78ac1125ced519d2f72b43882d57cf'){throw 'Missing exact verified Web SDK status'}
    }
    if(@(Get-ChildItem -LiteralPath "$cache/web-sdk" -Force).Count -ne 1){throw 'Unexpected SDK generation count'}
    Require-Refusal {& $tool @params -Action Install -Archive $bad} 'archive hash mismatch'
    [IO.File]::WriteAllText((Join-Path $good.root 'wang_embed.h'),'wrong')
    Require-Refusal {& $tool @params -Action Require} 'payload mismatch'
    Require-Refusal {& $tool @params -Action Install -Archive $VerifiedArchive} 'payload mismatch'
    if([IO.File]::ReadAllText((Join-Path $good.root 'wang_embed.h')) -cne 'wrong'){throw 'Damaged cache silently replaced'}
    @{test='scoped-web-sdk';actualOfficialInstall=$true;status=$true;require=$true;refusals=8;duplicateRefusedBeforeExtraction=$true;globalComplete=$false}|ConvertTo-Json -Compress
}finally{Close-BeRunCache $lease}
