#requires -Version 7.7
param([Parameter(Mandatory)][string]$Steps,[string]$ThemeDir,[string]$LayoutFile,[string]$PanelDir,[switch]$Matrix,[switch]$DataOnly)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
try {
    $build=[IO.Directory]::CreateDirectory("$root/build")
    if ($build.Attributes.HasFlag([IO.FileAttributes]::ReparsePoint)) {throw 'Linked build directory'}
    $kind=if($PanelDir){'panels'}elseif($LayoutFile){'layout'}elseif($ThemeDir){'styles'}else{'docking'}
    $out=Join-Path $build.FullName ($kind+'-'+[guid]::NewGuid().ToString('N'))
    try {
        & "$root/editor/tools/test-editor-contract.ps1" -LayoutSteps $Steps -PanelDir $PanelDir -LayoutFile $LayoutFile -ThemeDir $ThemeDir -TraceDir $out -Matrix:$Matrix | Out-Null
    } catch {
        if (!(Test-Path -LiteralPath "$out/summary.json" -PathType Leaf)) { throw }
    }
    $summary=Get-Content -LiteralPath "$out/summary.json" -Raw | ConvertFrom-Json -AsHashtable
    . "$root/editor/tools/layout-plan.ps1"
    $records=foreach ($run in $summary.runs) {
        $data=Get-Content -LiteralPath $run.report -Raw | ConvertFrom-Json -AsHashtable
        $data.folder="$($data.width)x$($data.height)-$($data.template)"
        # file: origins can ignore download on a sibling link. Embed only
        # the bounded, verified current frame, leaving Agent JSON compact.
        foreach ($row in $data.trace) {
            if (!$row.Contains('frame')) {continue}
            if ($row.layoutFile -cnotmatch '\Astep-[1-9][0-9]?\.bel\z') {throw 'Invalid layout attachment'}
            $path=Join-Path (Split-Path $run.report) $row.layoutFile
            $bytes=Read-BeLayoutFile $path
            if ([Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData($bytes)) -cne $row.layoutSha256) {
                throw 'Layout attachment digest mismatch'
            }
            $row.layoutBase64=[Convert]::ToBase64String($bytes)
        }
        $data
    }
    $payload=ConvertTo-Json -InputObject @($records) -Depth 12 -Compress -EscapeHandling EscapeHtml
    $template=[IO.File]::ReadAllText("$root/tools/docking-report.html")
    if ($PanelDir) { $template=$template.Replace('停靠布局验收','扩展面板验收') }
    if ($LayoutFile) { $template=$template.Replace('停靠布局验收','布局文件验收') }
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
