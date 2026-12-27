#requires -Version 7.7
# One immutable grouped plan, one native Studio build, one fresh host per case.
[CmdletBinding(DefaultParameterSetName='Run')]
param(
    [Parameter(Mandatory,ParameterSetName='Run')][string]$Project,
    [Parameter(Mandatory,ParameterSetName='Run')][string]$Group,
    [Parameter(Mandatory)][string]$Steps,
    [Parameter(Mandatory,ParameterSetName='Run')][string]$Output,
    [Parameter(Mandatory,ParameterSetName='Version')][switch]$VersionOnly
)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
. "$root/scripts/input-plan.ps1"
. "$PSScriptRoot/input-review.ps1"

function Get-InputDigest([byte[]]$Bytes){
    return [Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData($Bytes))
}
function Get-PmDocument([string]$ProjectRoot,[string]$Name){
    $file=Join-Path $ProjectRoot "PM/$Name"
    if ([IO.File]::Exists($file)) {return $file}
    return Join-Path $ProjectRoot "Editor/$Name"
}
function Get-InputLocation([string]$Path){
    if(!$Path -or $Path -match '^[\\/]' -or $Path -match '^[a-z]:($|[^\\/])' -or
       ($Path -replace '^[a-z]:[\\/]','') -match '[:<>"|?*\x00-\x1f]'){throw 'Expected a local file system path'}
    $absolute=[IO.Path]::TrimEndingDirectorySeparator([IO.Path]::GetFullPath($Path,$PWD.Path))
    if($absolute -notmatch '^[a-z]:\\[^:]+$' -or [IO.DriveInfo]::new([IO.Path]::GetPathRoot($absolute)).DriveType -eq 'Network'){
        throw 'Expected a local drive'
    }
    foreach($part in $absolute.Substring(3).Split('\')){
        if($part -match '[ .]$|^(con|prn|aux|nul|lpt[0-9¹²³]|com[0-9¹²³]) *(?:\.|$)'){throw 'Unsafe path segment'}
    }
    $dir=[IO.Directory]::GetParent($absolute)
    while($dir){
        if(!$dir.Exists -or $dir.Attributes.HasFlag([IO.FileAttributes]::ReparsePoint)){throw 'Expected existing unlinked parents'}
        $dir=$dir.Parent
    }
    return $absolute
}
function Read-InputBytes([string]$File){
    $item=Get-Item -LiteralPath (Get-InputLocation $File) -Force
    if($item -isnot [IO.FileInfo] -or $item.LinkType -or $item.Extension -ine '.tsv'){throw 'Expected a regular unlinked TSV'}
    $stream=$item.OpenRead()
    try{
        if($stream.Length -lt 1 -or $stream.Length -gt 65536){throw 'Expected 1..65536 TSV bytes'}
        $raw=[byte[]]::new($stream.Length)
        $stream.ReadExactly($raw)
        return ,$raw
    }finally{$stream.Dispose()}
}
function Write-InputFile([string]$Path,[string]$Text){
    $file=[IO.File]::Open($Path,'CreateNew','Write','None')
    try{$file.Write([Text.Encoding]::UTF8.GetBytes($Text))}finally{$file.Dispose()}
}
function Read-InputGroup([byte[]]$Raw,[string]$Base){
    $body=[Text.UTF8Encoding]::new($false,$true).GetString($Raw).Replace("`r`n","`n")
    if($body.EndsWith("`n")){$body=$body.Substring(0,$body.Length-1)}
    $blocks=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
    $current=$null
    foreach($line in $body.Split([char]10)){
        if($line -cmatch '\Acase\t([A-Za-z0-9][A-Za-z0-9_.-]{0,63})\t([A-Za-z0-9][A-Za-z0-9_.-]{0,63})\z'){
            $key="$($Matches[1])/$($Matches[2])"
            if($blocks.Count -ge 16 -or $blocks.ContainsKey($key)){throw "Duplicate case or more than 16 cases at $key"}
            $current=[Collections.Generic.List[string]]::new()
            $blocks.Add($key,$current)
        }else{
            if($null -eq $current -or $current.Count -ge 128){throw 'Expected case header or exceeded 128 instructions'}
            $current.Add($line)
        }
    }
    $plans=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
    foreach($key in $blocks.Keys){
        $lines=$blocks[$key]
        if(!$lines.Count -or !$lines[-1].StartsWith("expect`t",[StringComparison]::Ordinal)){
            throw "Each case must end with expect. Check $key"
        }
        $name=Join-Path $Base "plan-$($plans.Count).tsv"
        $text=$lines -join "`n"
        Write-InputFile $name $text
        $plan=Read-BeInputSteps $name
        if($plan.body -cne $text -or $plan.lines.Count -ne $lines.Count -or $plan.captures -lt 1 -or
           $plan.sha -cne (Get-InputDigest ([Text.Encoding]::UTF8.GetBytes($text)))){throw "Input plan digest mismatch at $key"}
        $plans.Add($key,$plan)
    }
    return ,$plans
}
function Invoke-InputMeasurement($Plan,[string]$Exe,[string]$Workspace,$Detail){
    $r=Invoke-BeInputCase $Plan $Exe $Workspace
    if($r.planSha256 -cne $Plan.sha -or $r.ok -isnot [bool] -or
       ($r.plan -join "`n") -cne $Plan.body -or
       (Get-InputDigest (Read-InputBytes "$Workspace/steps.tsv")) -cne $Plan.sha){
        throw 'Native case does not match the reviewed instructions'
    }
    $folder=Publish-BeInputCase $r $Workspace
    $verified=Test-BeInputReport $Plan "$folder/report.json"
    $Detail.report=Join-Path $folder 'report.json'
    $Detail.html=Join-Path $folder 'index.html'
    $Detail.reportSha256=(Get-FileHash -LiteralPath $Detail.report).Hash.ToLowerInvariant()
    $Detail.imageSha256=@(foreach($row in $r.trace){if($row.Contains('imageSha256')){$row.imageSha256}})
    $Detail.framesSha256=$verified.framesSha256
    $Detail.frame_hash=$verified.frame_hash
    $Detail.checks=$r.checks
    $Detail.failedStep=$r.failedStep
    $Detail.reason=$r.reason
    $Detail.observed=$r.observed
    $Detail.ok=$r.ok
    return Join-Path $folder $r.frames[-1]
}

$lease=New-BeRunCache
try{
    $base=$lease.FullName
    $file=Get-InputLocation $Steps
    $raw=Read-InputBytes $file
    $version=Get-InputDigest $raw
    $plans=Read-InputGroup $raw $base
    if($VersionOnly){$version;return}
    if($Group -cnotmatch '\A[A-Za-z0-9][A-Za-z0-9_.-]{0,63}\z'){throw 'Invalid PM group'}
    $projectPath=Get-InputLocation $Project
    $dest=Get-InputLocation $Output
    if([IO.Path]::Exists($dest) -or $dest.StartsWith($projectPath+'\',[StringComparison]::OrdinalIgnoreCase)){
        throw 'Output must be a new directory outside the project'
    }
    $board=Get-PmDocument $projectPath 'production.tsv'
    $manifest=Get-PmDocument $projectPath 'acceptance.tsv'
    $pm=(Get-Item -LiteralPath "$root/build/pm/blackengine-PM.exe").FullName
    $query=@('--project',$projectPath,'--agent','--section','acceptance','--group',$Group)
    $spec=Invoke-BeProcess $pm $query 30 | ConvertFrom-Json -AsHashtable -DateKind String
    if(!$spec.ok -or $spec.group -cne $Group -or $spec.version -cne $version -or
        $spec.revision -cne (Get-InputDigest (Read-InputBytes $board)) -or
        $spec.planRevision -cne (Get-InputDigest (Read-InputBytes $manifest))){
        throw "Review the PM snapshot and raw step version $version"
    }
    if($spec.pending.Count -ne $plans.Count){throw 'Step file and PM group have different case counts'}
    foreach($task in $spec.pending){
        if(!$plans.ContainsKey("$($task.task)/$($task.case)")){throw 'Step file and PM group differ'}
    }

    $exe=New-BeInputRunner "$base/bin"
    $binaryHash=(Get-FileHash -LiteralPath $exe).Hash.ToLowerInvariant()
    [void](New-Item -ItemType Directory -Path (Get-InputLocation $dest) -ErrorAction Stop)
    $lines=[Collections.Generic.List[string]]::new()
    $lines.Add("BECHECK1`t$version`t$($spec.revision)`t$($spec.planRevision)")
    $reviews=[Collections.Generic.List[object]]::new()
    $i=0
    foreach($task in $spec.pending){
        $i++
        $plan=$plans["$($task.task)/$($task.case)"]
        $detail=[ordered]@{group=$Group;task=$task.task;case=$task.case;ok=$false;version=$version
            revision=$spec.revision;planRevision=$spec.planRevision;planSha256=$plan.sha
            runnerSha256=$binaryHash;frame_hash='-';reason=''}
        $lastFrame=$null
        try{
            $lastFrame=Invoke-InputMeasurement $plan $exe "$base/case-$i" $detail
        }catch{
            $detail.reason='runner_error'
            $detail.error=$_.Exception.Message.Replace($base,'<lease>')
        }
        $result=if($detail.ok){'pass'}else{'fail'}
        $proof="case-$i.json"
        Write-InputFile "$dest/$proof" (ConvertTo-Json $detail -Depth 6 -Compress)
        $detail.lastFrame=$lastFrame
        $reviews.Add($detail)
        $lines.Add("result`t$Group`t$($task.task)`t$($task.case)`t$result`t$($detail.frame_hash)`t$proof")
    }
    $resultPath=Join-Path $dest 'results.tsv'
    $payload=$lines -join "`n"
    Write-InputFile $resultPath $payload
    $verdict=Invoke-BeProcess $pm ($query+@('--results',$resultPath)) 30 | ConvertFrom-Json -AsHashtable -DateKind String
    if(!$verdict.ok -or $verdict.group -cne $Group){throw 'PM did not produce an acceptance verdict'}
    # Re-read the original files before publishing a successful gate. A PM
    # verdict may already be stale, or the grouped steps may have changed.
    $stable=($version -ceq (Get-InputDigest (Read-InputBytes $file))) -and
        ($board -ceq (Get-PmDocument $projectPath 'production.tsv')) -and
        ($manifest -ceq (Get-PmDocument $projectPath 'acceptance.tsv')) -and
        ($spec.revision -ceq (Get-InputDigest (Read-InputBytes $board))) -and
        ($spec.planRevision -ceq (Get-InputDigest (Read-InputBytes $manifest))) -and
        ($verdict.version -ceq $version -and $verdict.revision -ceq $spec.revision -and $verdict.planRevision -ceq $spec.planRevision) -and
        ((Get-InputDigest (Read-InputBytes $resultPath)) -ceq (Get-InputDigest ([Text.Encoding]::UTF8.GetBytes($payload))))
    if(!$stable){
        $verdict.ready=$false;$verdict.allReady=$false
        $verdict.snapshotChanged=$true
    }
    $verdict.output=$dest
    $json=ConvertTo-Json -InputObject $verdict -Depth 8 -Compress
    Write-InputFile "$dest/acceptance.json" $json
    Write-InputFile "$dest/index.html" (New-InputReviewHtml $verdict $reviews $dest)
    $json
    if(!$verdict.ready){throw 'Studio input acceptance failed. Inspect acceptance.json and case-*.json.'}
}finally{Close-BeRunCache $lease}
