#requires -Version 7.5
# A reviewed overlay on the immutable gameplay export. The bare demo remains pinned.
param([Parameter(Mandatory)][string]$Stage)
$ErrorActionPreference='Stop'
if ([IO.Path]::GetFileName($Stage) -cnotmatch '^\.be-create-[a-f0-9]{32}$') {throw 'Expected a new gameplay staging directory'}
$file="$Stage/src/Rules.wang"
$rules=[IO.File]::ReadAllText($file).Replace("`r`n","`n")
if ([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($rules))) -cne '8F103EB8F2DB4FD38BEE2BBF0E24067516CEAD210526913260A74505ED4EE995') {
    throw 'Review the 2D hit feedback before changing the demo revision'
}
foreach($edit in (Get-Content "$PSScriptRoot/hit.json" -Raw | ConvertFrom-Json)){
    if(!$rules.Contains($edit.match)){throw 'Unexpected Demo2D hit adapter revision'}
    $rules=$rules.Replace($edit.match,$edit.replacement)
}
[IO.File]::WriteAllText($file,$rules)
