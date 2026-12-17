#requires -Version 7.7
# Verify the sample themes or a rejected admin stylesheet against the same fixed plan.
param([Parameter(Mandatory)][string]$Summary,[switch]$Rejected)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=Split-Path $PSScriptRoot
. "$root/scripts/guard.ps1"
. "$root/editor/tools/layout-plan.ps1"
$plan=Read-BeLayoutPlan "$root/examples/input/styles.steps.tsv"
$lease=New-BeRunCache
try {
    $path=$lease.FullName
    foreach($size in -1,49153,49152){
        if ($size -ge 0){[IO.File]::WriteAllBytes("$path/theme.css",[byte[]]::new($size))}
        $refused=$false
        try {$files=Read-BeProjectStyles $path} catch {$refused=$true}
        if ($refused -ne ($size -ne 49152)){throw "Unexpected result for $size bytes"}
    }
    [IO.File]::WriteAllText("$path/toolbar.beui",'never copy project actions')
    $files=Read-BeProjectStyles $path
    if ($files.Count -ne 1 -or $files['theme.css'].Length -ne 49152){throw 'Unexpected data imported'}
} finally {Close-BeRunCache $lease}
$proof=Get-Content -LiteralPath $Summary -Raw | ConvertFrom-Json -AsHashtable
if ($proof.ok -eq $Rejected.IsPresent -or $proof.runs.Count -notin 2,6 -or $proof.planSha256 -cne $plan.sha -or
    $proof.backend -cne 'recording'){throw 'Unexpected style proof'}
$seen=@{}
foreach($run in $proof.runs){
    $id="$($run.width)x$($run.height)-$($run.template)"
    $dir=Split-Path $run.report
    if ($seen[$id] -or $id -cnotmatch '^(1920x1080|2560x1440|3840x2088)-demo[23]d$'){throw "Unexpected run $id"}
    $seen[$id]=$true
    $data=Get-Content -LiteralPath $run.report -Raw | ConvertFrom-Json -AsHashtable
    if ($data.ok -ne $proof.ok -or $data.checks -ne 1 -or $data.trace.Count -ne 5 -or
        $data.events -lt 6 -or $data.styles.unity.error){throw "Invalid style result $id"}
    if ($Rejected) {
        if (!$run.styles.admin.error -or $run.failedStep -ne 5 -or $run.styles.admin.applied){throw 'Missing rejected stylesheet'}
    } else {
        foreach ($style in $data.styles.Values) {
            $expected=(Get-FileHash -LiteralPath "$root/editor/examples/Styles/Editor/$($style.file)").Hash.ToLowerInvariant()
            if ($style.observed -cne $expected -or $style.applied -cne $expected -or $style.error){throw "Wrong theme $id"}
        }
    }
    $hits='^PlayMode\t','^prefs:CardBuild\t','^DebugStyles\t','^ext:'
    for($i=1;$i -le 4;$i++){
        $frame="step-$i"
        if ($data.frames[$frame] -ne (Get-FileHash -LiteralPath "$dir/$frame.png").Hash -or
            !(Select-String -LiteralPath "$dir/$frame.hits.tsv" -Pattern $hits[$i-1] -Quiet)){
            throw "Incomplete screenshot or hit data $id $frame"
        }
    }
}
"Verified $($seen.Count) theme runs, rejected=$($Rejected.IsPresent)"
