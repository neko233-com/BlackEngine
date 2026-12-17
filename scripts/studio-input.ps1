#requires -Version 7.7
param([Parameter(Mandatory)][string]$Steps,[switch]$DataOnly)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/input-plan.ps1"
$plan=Read-BeInputSteps $Steps
$run=New-BeRunCache
try {
    $exe=New-BeInputRunner "$($run.FullName)/bin"
    $case="$($run.FullName)/case"
    $result=Invoke-BeInputCase $plan $exe $case
    $folder=Publish-BeInputCase $result $case
    $verified=Test-BeInputReport $plan "$folder/report.json"
    if ($DataOnly) {
        $verified.steps=$result.steps
        $verified.report="$folder/report.json"
        $verified | ConvertTo-Json -Compress
    } else {
        "Studio input  |  $($result.checks) checks  |  $($result.frames.Count) frames  |  ok=$($result.ok)"
        "$folder/index.html"
        "$folder/report.json"
    }
} finally { Close-BeRunCache $run }
if (!$result.ok) { exit 1 }
exit 0
