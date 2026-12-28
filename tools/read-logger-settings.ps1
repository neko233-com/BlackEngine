#requires -Version 7.7
param([string]$Project)
$ErrorActionPreference='Stop'
$values=[ordered]@{debug=$false;info=$true;warn=$true;error=$true;DebugConsole=$false}
if ($Project -and [IO.Path]::Exists("$Project/logger.settings.json")) {
    $file=Get-Item -LiteralPath "$Project/logger.settings.json" -Force
    if ($file.PSIsContainer -or $file.LinkType -or $file.Length -gt 4096) { throw 'Invalid logger.settings.json file' }
    $data=Get-Content -LiteralPath $file.FullName -Raw | ConvertFrom-Json -AsHashtable -DateKind String
    if ($data -isnot [Collections.IDictionary]) { throw 'Expected a logger.settings.json object' }
    foreach ($key in $data.Keys) {
        if ($key -cnotin $values.Keys -or $data[$key] -isnot [bool]) { throw "Invalid logger switch: $key" }
        $values[$key]=$data[$key]
    }
}
$mask=0
foreach ($key in 'error','warn','info','debug') { $mask=2*$mask+[int]$values[$key] }
[pscustomobject]@{mask=$mask;DebugConsole=$values.DebugConsole;settings=$values}
