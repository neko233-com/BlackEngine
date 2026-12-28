#requires -Version 7.7
# Only the native inspector parses the Cubism declarations. The host verifies
# each filesystem component before allowing a second pass to follow references.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Project,
    [Parameter(Mandatory)][string]$Asset,
    [string]$SampleMs='0',
    [string]$WebStage,
    [switch]$MobileScene
)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/wang.ps1"

function Get-Live2DInput([string]$Relative,[long]$Limit) {
    $cursor=$root
    $parts=$Relative.Split('/')
    for ($i=0;$i -lt $parts.Length;$i++) {
        $part=$parts[$i]
        if (!$part -or $part.Trim() -cne $part -or $part.EndsWith('.') -or $part.EndsWith('~') -or
            $part -match '[\x00-\x1f\x7f\\:*?"<>|%#]' -or $part -match '^(?:con|aux|nul|prn|com[1-9]|lpt[1-9])(?:\.|$)') {
            throw "Unsafe Live2D path: $Relative"
        }
        $exact=$false
        foreach ($entry in [IO.Directory]::EnumerateFileSystemEntries($cursor,$part)) {
            if ([IO.Path]::GetFileName($entry).Equals($part,[StringComparison]::Ordinal)) { $exact=$true; break }
        }
        if (!$exact) { throw "Missing or case-mismatched Live2D input: $Relative" }
        $cursor=[IO.Path]::Combine($cursor,$part)
        $item=Get-Item -LiteralPath $cursor -Force
        if ($item.LinkType -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw "Linked Live2D input: $Relative"
        }
        if ($i -lt $parts.Length-1 -and !$item.PSIsContainer) { throw "Expected a Live2D folder: $Relative" }
    }
    if ($item.PSIsContainer -or (!$IsWindows -and ($item.UnixStat.ItemType -ne 'File' -or $item.UnixStat.HardlinkCount -ne 1)) -or
        $item.Length -lt 1 -or $item.Length -gt $Limit) { throw "Expected a nonempty regular Live2D file within size limits: $Relative" }
    return $item
}

function Invoke-Live2DPass([string[]]$Arguments) {
    Push-Location -LiteralPath $root
    try { $lines=@(Invoke-BeProcess $exe $Arguments 60 -SlotWaitSeconds 25) }
    finally { Pop-Location }
    if ($lines.Count -ne 1) { throw 'Expected one Live2D inspection report' }
    $json=$lines[0] | ConvertFrom-Json -DateKind String
    if ($json.ok -ne $true) { throw "Live2D inspection failed: $($json.error)" }
    if ($json.format -cne 'be.live2d-inspect/1' -or $json.asset -cne $Asset -or
        $json.modelSha256 -notmatch '^[a-fA-F0-9]{64}$' -or $json.files -isnot [array]) { throw 'Unexpected Live2D report' }
    return $json
}

if ($SampleMs -cnotmatch '\A[0-9]{1,8}\z' -or [long]$SampleMs -gt 86400000) { throw 'Expected a sample time in 0..86400000 ms' }
if ($Asset -cnotmatch '\Aassets/(?:[^/]+/)*[^/]+\.model3\.json\z' -or $Asset.Length -gt 1024) {
    throw 'Expected assets/.../name.model3.json'
}
$root=[IO.Path]::TrimEndingDirectorySeparator($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Project))
$directory=Get-Item -LiteralPath $root -Force
if (!$directory.PSIsContainer) { throw 'Expected a BlackEngine project directory' }
while ($directory) {
    if ($directory.LinkType -or ($directory.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'Linked Live2D project directory' }
    $directory=$directory.Parent
}
$marker=Get-Live2DInput 'blackengine.project.json' 4MB
$declaration=Get-Live2DInput $Asset 4MB
$engine=Split-Path -Parent $PSScriptRoot
$storage=if(Get-BeInstalledBundle){Get-BeInstalledData}else{$engine}
$built=Invoke-BeBuildBin -Wang (Get-Wang) -Entry (Join-Path $engine 'src/tools/Live2DInspect.wang') -OutDir (Join-Path $storage 'build/live2d-inspect') `
    -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 180 -Root $engine -SlotWaitSeconds 30
$exe=$built.Exe.FullName
$inventory=Invoke-Live2DPass @($Asset,'--inventory')
$prefix=$Asset.Substring(0,$Asset.LastIndexOf('/')+1)
$inputs=[ordered]@{ 'blackengine.project.json'=$marker; $Asset=$declaration }
foreach ($file in $inventory.files) {
    $relative=$prefix+$file
    $inputs[$relative]=Get-Live2DInput $relative 128MB
}
$report=Invoke-Live2DPass @($Asset,'--inspect',$inventory.modelSha256,$SampleMs)
if ($report.modelSha256 -cne $inventory.modelSha256 -or $report.sampleMs -ne [long]$SampleMs -or $report.core -ne $false) {
    throw 'Unexpected Live2D model or sample time'
}
foreach ($pair in $inputs.GetEnumerator()) {
    $current=Get-Live2DInput $pair.Key 128MB
    if ($current.Length -ne $pair.Value.Length -or $current.LastWriteTimeUtc -ne $pair.Value.LastWriteTimeUtc) {
        throw "Live2D input changed during inspection: $($pair.Key)"
    }
}
if($WebStage){
    . "$PSScriptRoot/player-boundary.ps1"
    $selection=& "$PSScriptRoot/live2d-package.ps1" -Action resolve -Project $root
    if($MobileScene){
        . "$PSScriptRoot/live2d/mobile.ps1"
        $scene=Get-BeLive2DSelection $root
        if(!$selection.enabled -or !$scene -or !$scene.scene -or $Asset -cnotin $scene.models){throw 'Model not selected for mobile scene'}
    }elseif(!$selection.enabled -or $selection.model -cne $Asset){throw 'Model not selected for Web export'}
    $stage=Get-Item -LiteralPath $WebStage -Force
    if(!$stage.PSIsContainer -or $stage.LinkType -or $stage.FullName -eq $root){throw 'Expected a fresh Web stage'}
    $paths=@($Asset.Substring($prefix.Length))+@($inventory.files)
    $table=[Collections.Generic.List[object]]::new()
    foreach($path in $paths){
        $item=$inputs[$prefix+$path]
        Assert-BePlayerInput $item.FullName $root
        $table.Add([ordered]@{name=$path;bytes=$item.Length})
    }
    $index=[ordered]@{format='be.live2d/1';files=$table}|ConvertTo-Json -Depth 4 -Compress
    $header=[Text.Encoding]::UTF8.GetBytes($index)
    if($header.Length -gt 4MB){throw 'Live2D file table too large'}
    $destination=Join-Path $stage.FullName 'be-live2d.bin'
    $out=[IO.File]::Open($destination,'CreateNew','Write','None')
    try{
        $out.Write([Text.Encoding]::ASCII.GetBytes('L2D1'))
        $out.Write([BitConverter]::GetBytes([int]$header.Length))
        $out.Write($header)
        foreach($path in $paths){
            $old=$inputs[$prefix+$path]
            $item=Get-Live2DInput ($prefix+$path) 128MB
            if($item.Length -ne $old.Length -or $item.LastWriteTimeUtc -ne $old.LastWriteTimeUtc){throw "Live2D file changed: $path"}
            $stream=$item.OpenRead()
            try{
                if($path -ceq $report.moc){
                    $signature=[byte[]]::new(4)
                    $stream.ReadExactly($signature)
                    if([Text.Encoding]::ASCII.GetString($signature) -cne 'MOC3'){throw 'Expected a Cubism MOC3 file'}
                    $stream.Position=0
                }
                $stream.CopyTo($out)
                if($stream.Position -ne $old.Length){throw "Live2D file length changed: $path"}
            }finally{$stream.Dispose()}
        }
    }finally{$out.Dispose()}
}
$report | ConvertTo-Json -Depth 12 -Compress
