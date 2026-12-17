#requires -Version 7.7
param([Parameter(Mandatory)][string]$Steps,[string]$ThemeDir,[switch]$Matrix,[switch]$DataOnly)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
try {
    $build=[IO.Directory]::CreateDirectory("$root/build")
    if ($build.Attributes.HasFlag([IO.FileAttributes]::ReparsePoint)) {throw 'Linked build directory'}
    $kind=if($ThemeDir){'styles'}else{'docking'}
    $out=Join-Path $build.FullName ($kind+'-'+[guid]::NewGuid().ToString('N'))
    try {
        & "$root/editor/tools/test-editor-contract.ps1" -LayoutSteps $Steps -ThemeDir $ThemeDir -TraceDir $out -Matrix:$Matrix | Out-Null
    } catch {
        if (!(Test-Path -LiteralPath "$out/summary.json" -PathType Leaf)) { throw }
    }
    $summary=Get-Content -LiteralPath "$out/summary.json" -Raw | ConvertFrom-Json -AsHashtable
    $records=foreach ($run in $summary.runs) {
        $data=Get-Content -LiteralPath $run.report -Raw | ConvertFrom-Json -AsHashtable
        $data.folder="$($data.width)x$($data.height)-$($data.template)"
        $data
    }
    $payload=ConvertTo-Json -InputObject @($records) -Depth 12 -Compress -EscapeHandling EscapeHtml
    $template=[IO.File]::ReadAllText("$root/tools/docking-report.html")
    if ($ThemeDir) { $template=$template.Replace('停靠布局验收','项目主题验收') }
    if (!$template.Contains('__BE_DATA__')) {throw 'Missing docking report template'}
    [IO.File]::WriteAllText("$out/index.html",$template.Replace('__BE_DATA__',$payload))
    $summary.html="$out/index.html"
    if ($DataOnly) { $summary|ConvertTo-Json -Depth 6 -Compress }
    else {
        "Editor $kind  |  recording  |  $($summary.runs.Count) runs  |  ok=$($summary.ok)"
        "$out/index.html"
        "$out/summary.json"
    }
    if (!$summary.ok) { exit 1 }
} catch {
    if (!$DataOnly) {throw}
    @{ok=$false;error=$_.Exception.Message}|ConvertTo-Json -Compress
    exit 2
}
exit 0
