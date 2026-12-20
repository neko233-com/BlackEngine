#requires -Version 7.5
param(
    [Parameter(Mandatory)][string]$Workbook,
    [Parameter(Mandatory)][string]$Sheet,
    [string]$ExcelRoot=$env:BLACKENGINE_EXCEL_HOME
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=Split-Path $PSScriptRoot
. "$PSScriptRoot/guard.ps1"
if(!$ExcelRoot){$ExcelRoot=Join-Path (Split-Path $root) 'wang-excel'}
if(!(Test-Path -LiteralPath "$ExcelRoot/tools/export.wang" -PathType Leaf)){
    throw 'Missing private wang-excel. Set BLACKENGINE_EXCEL_HOME to the local private checkout.'
}
$ExcelRoot=(Resolve-Path -LiteralPath $ExcelRoot).Path
$file=Get-Item -LiteralPath $Workbook
if($file.PSIsContainer -or $file.LinkType -or $file.Extension -ine '.xlsx' -or $file.Length -lt 22 -or $file.Length -gt 128MB){
    throw 'Expected a regular .xlsx file of at most 128 MiB'
}
if($Sheet.Length -gt 64 -or $Sheet.Contains([char]0)){throw 'Invalid sheet name'}
$lease=New-BeRunCache
try{
    $base=$lease.FullName
    $wang=Get-Wang
    Copy-Item -LiteralPath $file.FullName -Destination "$base/source.xlsx"
    [IO.File]::WriteAllText("$base/sheet.txt",$Sheet,[Text.UTF8Encoding]::new($false))
    # All inputs and outputs used by Wang are relative to an isolated working
    # directory. Neither the project nor the workbook supplies executable code.
    Push-Location -LiteralPath $ExcelRoot
    try{
        Invoke-BeBuildBin -Wang $wang -Entry 'tools/export.wang' -OutDir "$base/xlsx" -Root $ExcelRoot -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 240 | Out-Null
    }finally{Pop-Location}
    Push-Location -LiteralPath $root
    try{
        Invoke-BeBuildBin -Wang $wang -Entry 'src/tools/CheckConfig.wang' -OutDir "$base/engine" -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 240 | Out-Null
    }finally{Pop-Location}
    Push-Location -LiteralPath $base
    try{
        try{
            $timing=Invoke-BeProcess (Join-Path "$base/xlsx" (Get-BeExecutableName 'wang-excel')) @('source.xlsx','--sheet-file','items.json') 180 -ErrorFile "$base/import.err"
            $data=Invoke-BeProcess (Join-Path "$base/engine" (Get-BeExecutableName 'blackengine')) @() 180 -ErrorFile "$base/check.err"
        }catch{
            $message=foreach($f in 'import.err','check.err'){
                if(Test-Path -LiteralPath $f){Get-Content -LiteralPath $f -TotalCount 6}
            }
            if($message){throw "Table import failed. $($message -join ' ')"}
            throw
        }
    }finally{Pop-Location}
    $report=ConvertFrom-Json -InputObject $data -AsHashtable
    $hash=(Get-FileHash -LiteralPath "$base/items.json").Hash.ToLowerInvariant()
    if($report.schema -cne 'blackengine.table/1' -or $report.rows -lt 1 -or $hash -cne $report.sha256){
        throw 'Engine table gate failed'
    }
    if($timing -cnotmatch '^xlsx_ms=([0-9]+) export_ms=([0-9]+) bytes=([0-9]+)$'){throw 'Missing export metrics'}
    $report.xlsx_ms=[long]$Matches[1]
    $report.export_ms=[long]$Matches[2]
    $report.bytes=[long]$Matches[3]
    $report.sheet=$Sheet
    $report.sourceSha256=(Get-FileHash -LiteralPath "$base/source.xlsx").Hash.ToLowerInvariant()
    $folder=$root
    foreach($name in 'build','tables'){
        $d=[IO.Directory]::CreateDirectory((Join-Path $folder $name))
        if($d.Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Unsafe output directory'}
        $folder=$d.FullName
    }
    $target=Join-Path $folder "$hash.json"
    if(![IO.File]::Exists($target)){
        try{[IO.File]::Move("$base/items.json",$target,$false)}
        catch [IO.IOException]{if(![IO.File]::Exists($target)){throw}}
    }
    if((Get-Item -LiteralPath $target).LinkType -or (Get-FileHash -LiteralPath $target).Hash -ine $hash){throw 'Conflicting table output'}
    $report.path=$target
    $report | ConvertTo-Json -Depth 4 -Compress
}finally{Close-BeRunCache $lease}
